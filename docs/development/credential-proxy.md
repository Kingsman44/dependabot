# Credential Proxy — Design Spec

**Date**: 2026-04-03 (updated 2026-04-12)
**Scope**: Isolate credentials from updater containers using a MITM proxy for Docker Compose, Kubernetes, and Standalone (GitLab CI)
**Approach**: Reuse `dependabot/proxy` image as a compose sidecar service with `network_mode: "host"` and dynamic port allocation

## Background

The updater container currently receives all credential environment variables (`SETTINGS__GITLAB_ACCESS_TOKEN`,
`SETTINGS__GITHUB_ACCESS_TOKEN`, `SETTINGS__GITLAB_AUTH_TOKEN`, registry credential env vars) via direct
environment variable inheritance. In Docker Compose mode, the `x-updater` block merges all `SETTINGS__*` vars
from `x-environment` via `<<: *environment_variables`. In Kubernetes mode, the updater pod template includes
`secretRef` entries for the credentials Secret and registries Secret in its `envFrom`.

In Standalone mode (GitLab CI), the updater runs inside a per-ecosystem container image
(`andrcuns/dependabot-gitlab-bundler`, etc.) orchestrated by the core image via Docker Compose through DinD.

Since updaters execute arbitrary package manager code (install scripts, build hooks, etc.), a compromised or
malicious package could exfiltrate these credentials.

The [dependabot-cli](https://github.com/dependabot/cli) solves this with a three-part architecture:

1. A **proxy container** (`ghcr.io/dependabot/proxy`) that holds credentials in `/config.json` and performs
   MITM TLS interception via a per-run generated CA keypair
2. Two **Docker networks** — an internal-only network (where the updater lives) and a bridged network (with
   external access). The proxy bridges both.
3. The **updater** has no credentials, no direct internet — all traffic is forced through the proxy via
   `HTTP_PROXY`/`HTTPS_PROXY`, and it only receives `credentials-metadata` (secrets stripped) in its job file

Key CLI files:

- `internal/infra/proxy.go` — proxy container lifecycle
- `internal/infra/cadetails.go` — CA keypair generation
- `internal/infra/network.go` — Docker network creation (internal + bridge)
- `internal/infra/updater.go` — updater container setup with proxy env vars
- `internal/infra/config.go` — proxy config structure (`all_credentials` + `ca`)
- `internal/infra/run.go` — orchestration: credential expansion, container lifecycle
- `cmd/dependabot/internal/cmd/update.go` — credentials-metadata scrubbing (lines 390-401)

## Architecture

### Overview

When proxy mode is enabled (`SETTINGS__CREDENTIAL_PROXY_ENABLED=true`), the proxy runs as a **second service
in the same Docker Compose configuration** as the updater. Both services use `network_mode: "host"` (sharing
the DinD host's network namespace), and the proxy listens on a dynamically allocated ephemeral port to avoid
collisions with parallel update runs.

The proxy is integrated directly into the compose YAML that `Container::Compose::Runner` generates (via the
`Container::Compose::Proxy` concern), rather than being orchestrated via separate Docker CLI commands. Docker
Compose handles networking, lifecycle, dependencies, and cleanup.

**Why no network isolation**: The DinD architecture requires `network_mode: "host"` because the updater needs
to reach the database service running on the host. Dropping host network mode would break database
connectivity. The dependabot-cli's dual-network approach doesn't apply here because the updater has legitimate
network dependencies beyond the proxy.

**Why dynamic ports**: Since multiple updaters can run in parallel (each in its own compose project), a fixed
port (like the proxy default `:1080`) would cause binding conflicts. Each proxy instance gets a unique
ephemeral port via `TCPServer.new("127.0.0.1", 0)`.

### What the Updater Loses

- `SETTINGS__GITLAB_ACCESS_TOKEN`
- `SETTINGS__GITHUB_ACCESS_TOKEN`
- `SETTINGS__GITLAB_AUTH_TOKEN`
- Registry credential env vars (any `${{ENV_VAR}}` references from registries config)
- `SSL_CERT_FILE` (the proxy handles outgoing TLS instead)
- User proxy env vars (`http_proxy`, `https_proxy`, `no_proxy` and uppercase variants) — forwarded to proxy only

### What the Updater Keeps

- All non-credential `SETTINGS__*` vars (`SETTINGS__GITLAB_URL`, `SETTINGS__LOG_LEVEL`, etc.)
- `SETTINGS__METRICS` (forced `false`)
- `RAILS_ENV`
- Database connection variables (inherited via compose environment)

### What the Updater Gains

- `http_proxy` → `http://localhost:<dynamic-port>`
- `https_proxy` → `http://localhost:<dynamic-port>`
- `HTTP_PROXY` → `http://localhost:<dynamic-port>` (uppercase variant for dependabot-core helpers)
- `HTTPS_PROXY` → `http://localhost:<dynamic-port>` (uppercase variant for dependabot-core helpers)
- `PROXY_CA_CERT` → base64-encoded proxy CA certificate (decoded by `CertWrapper` on startup)
- `SETTINGS__GITHUB_ACCESS_TOKEN` → `""` (blank, not nil — prevents `MissingCredentials` errors when
  the original token was configured)
- `CUSTOM_CA_CERT` → base64-encoded custom SSL cert (if proxy has a custom cert)

### Credential Flow

```
Orchestrator (standalone or service mode)
  │
  ├── Dependabot::Proxy::Context.call
  │     ├── Generate RSA 2048 CA keypair (1-day validity)
  │     ├── Build config JSON: {all_credentials: [...], ca: {cert:, key:}}
  │     └── Return Proxy::Config value object (raw PEM strings)
  │
  ├── Compute deny_vars from CredentialsConfig + registry secret env var names
  │
  └── Compose::Runner.call(proxy_config:, deny_vars:)
        │
        ├── Proxy concern prepended (when credential_proxy_enabled?)
        │
        ├── Build compose YAML with two services:
        │     ├── updater: image, filtered env (deny_vars stripped, proxy vars added), depends_on proxy
        │     └── proxy: image, host network, PROXY_CONFIG (base64 JSON), dynamic port
        │
        ├── docker compose -f - run updater ...
        │     ├── Compose starts proxy service first (depends_on: service_started)
        │     └── Updater starts, all HTTP/HTTPS goes through proxy at localhost:PORT
        │
        └── Teardown (ensure):
              ├── Collect proxy logs → parse → persist to UpdateLogs
              └── docker compose rm (if delete_updater_container? enabled)
```

## SSL Certificate Handling

### Current State (Without Proxy)

Custom SSL certificates (for self-hosted GitLab instances) are passed to the updater container as a
base64-encoded `CUSTOM_CA_CERT` environment variable. The `CertWrapper` concern decodes it, writes to
`/usr/local/share/ca-certificates/`, and runs `update-ca-certificates` inside the updater before the
update process starts. The base64 encoding is done by `Compose::Runner#encoded_custom_cert` which reads
the file at `SSL_CERT_FILE`.

### With Proxy

Custom SSL certificates are forwarded to the **proxy container** (via `PROXY_CUSTOM_CA_CERT`), since the
proxy is now the component making outgoing TLS connections to GitLab and registries. The custom cert is
also passed to the updater (via `CUSTOM_CA_CERT`) for any direct connections.

The updater additionally receives the **proxy's generated CA cert** (`PROXY_CA_CERT`) so it trusts the
proxy's MITM certificates. `CertWrapper` detects `credential_proxy_enabled?` and installs the proxy CA
cert instead of the custom cert.

All cert values are base64-encoded by the `Compose::Proxy` concern (via `base_encode`) at compose time.
The `Proxy::Config` value object holds only raw PEM strings — base64 encoding is deploy-mode-specific.

```
Custom cert (SSL_CERT_FILE)          Generated CA (per-run)
        │                                    │
        v                                    │
  Proxy container                            │
  - PROXY_CUSTOM_CA_CERT (base64)            │
  - PROXY_CONFIG contains CA cert+key        │
  - trusts real servers via custom cert       │
        │                                    v
        │                             Updater container
        │                             - PROXY_CA_CERT (base64, installed by CertWrapper)
        │                             - CUSTOM_CA_CERT (base64, for direct connections)
        │                             - trusts proxy via generated CA
        │                                    │
        +<------- all HTTP(S) traffic -------+
        │         via http_proxy/https_proxy
        v
  Real servers (GitLab, registries)
```

## Compose Mode (Implemented)

### Compose Service Integration

The proxy is added as a second service in the compose YAML, not managed via separate Docker CLI commands.
The `Container::Compose::Proxy` module is prepended onto `Container::Compose::Runner` when
`UpdaterConfig.credential_proxy_enabled?` is true.

The `Proxy` concern overrides key methods:

- **`initialize`** — accepts `proxy_config:` and `deny_vars:` keyword args
- **`compose_conf`** — returns YAML with both `updater` and `proxy` services
- **`updater_service`** — calls `super` then strips `deny_vars` + user proxy vars, adds proxy env vars,
  adds `depends_on: { proxy: { condition: service_started } }`
- **`cert_env_vars`** — returns `PROXY_CA_CERT` instead of `CUSTOM_CA_CERT`
- **`pull_images`** — pulls proxy image before calling `super` for updater image
- **`run_teardown!`** — collects proxy logs before calling `super` for compose rm

### Proxy Service Configuration

```yaml
services:
  updater:
    image: "andrcuns/dependabot-gitlab-bundler:version"
    network_mode: "host"
    environment:
      # ... non-credential SETTINGS__* vars ...
      SETTINGS__METRICS: "false"
      RAILS_ENV: standalone
      http_proxy: "http://localhost:54321"
      HTTP_PROXY: "http://localhost:54321"
      https_proxy: "http://localhost:54321"
      HTTPS_PROXY: "http://localhost:54321"
      PROXY_CA_CERT: "<base64-encoded CA cert>"
      CUSTOM_CA_CERT: "<base64-encoded custom cert>" # if applicable
      SETTINGS__GITHUB_ACCESS_TOKEN: "" # blank if originally configured
    depends_on:
      proxy:
        condition: service_started
  proxy:
    image: "andrcuns/dependabot-proxy:latest"
    network_mode: "host"
    cap_drop: ["ALL"]
    command: ["-addr", ":54321"]
    environment:
      PROXY_CONFIG: "<base64-encoded JSON with credentials + CA>"
      PROXY_CUSTOM_CA_CERT: "<base64-encoded custom cert>" # if applicable
      http_proxy: "http://corporate:8080" # forwarded if set by user
```

### Environment Variable Filtering (Denylist Approach)

The implementation uses a **denylist** approach — only known credential variables are stripped from the
updater environment. Everything else passes through unchanged.

**Denied variables (computed per run):**

- `SETTINGS__GITLAB_ACCESS_TOKEN`, `SETTINGS__GITHUB_ACCESS_TOKEN`, `SETTINGS__GITLAB_AUTH_TOKEN`
  (from `CredentialsConfig.config_attributes` with `env_prefix`)
- Registry secret env var names (any `${{VAR}}` patterns from registry configurations)
- `SSL_CERT_FILE` (original host value stripped)
- User proxy env vars (`http_proxy`, `https_proxy`, `no_proxy` and uppercase variants — forwarded to proxy only)

**Added variables:**

- `http_proxy` / `HTTP_PROXY` / `https_proxy` / `HTTPS_PROXY` → `http://localhost:<dynamic-port>`
  (both cases required: lowercase for Unix tools, uppercase for dependabot-core's npm/yarn helpers)
- `PROXY_CA_CERT` → base64-encoded proxy CA certificate
- `CUSTOM_CA_CERT` → base64-encoded custom cert (from proxy config, if present)
- `SETTINGS__GITHUB_ACCESS_TOKEN` → `""` (blank string, only if originally configured)

### DinD Considerations

All Docker operations happen inside the Docker-in-Docker daemon. The worker container talks to the Docker
daemon in DinD via `DOCKER_HOST=tcp://docker:2376`. Containers run inside DinD, not on the worker's
filesystem. This means:

- Bind-mounts and `docker cp` from the worker's filesystem don't reach DinD containers
- All configuration must be passed via **environment variables** (base64-encoded where needed)
- The compose YAML is piped via stdin (`docker compose -f - run`)
- `network_mode: "host"` means both proxy and updater share DinD's network namespace

### Orchestration (Standalone vs Service Mode)

Two orchestrators exist for different contexts:

**`Container::Orchestrator`** — Used in standalone mode (GitLab CI). Fetches project configuration via
`Dependabot::Config::Fetcher`, builds `proxy_config` and `deny_vars`, delegates to `Compose::Runner`.
Does not support per-project GitLab tokens (returns `nil`).

**`Container::ServiceMode::Orchestrator`** — Used in service mode (web application). A concern that
provides the same `proxy_config`/`deny_vars` logic but reads from the `Project` model (supporting
per-project tokens). Dispatches to the appropriate runner based on `UpdaterConfig.deploy_mode`.

Both orchestrators:

1. Build full credentials via `Credentials.call(gitlab_access_token, with_secrets: true)`
2. Get registry credentials via `configuration.allowed_registries("*", with_secrets: true)`
3. Pass both to `Dependabot::Proxy::Context.call` to generate the `Proxy::Config`
4. Compute `deny_vars` from `CredentialsConfig.config_attributes` + `registries.secret_env_var_names`
5. Delegate to `Compose::Runner.call(**base_args, proxy_config:, deny_vars:)`

## Kubernetes Mode (Not Yet Implemented)

### Sidecar Architecture

In Kubernetes, the proxy will run as a **sidecar container** in the same pod as the updater. Since
containers in a pod share a network namespace, the updater reaches the proxy at `localhost:1080` (fixed
port is safe since pods are isolated).

Network isolation will be enforced via a **NetworkPolicy** instead of Docker networks.

### Helm Chart Resources (created once at install)

**NetworkPolicy** — a single static policy applying to all updater pods via label selector
(`app.kubernetes.io/component: updater`, already set in `_updater.tpl` line 14):

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: {{ fullname }}-updater
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/component: updater
  policyTypes:
    - Egress
  egress:
    # DNS resolution
    - ports:
        - port: 53
          protocol: UDP
        - port: 53
          protocol: TCP
    # Database access
    - to:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: postgresql
      ports:
        - port: 5432
          protocol: TCP
    # Intra-pod traffic (updater <-> proxy sidecar on localhost)
    # is implicit and not subject to NetworkPolicy
```

**Updated RBAC** — the service account Role (currently only `pods` and `pods/log`) gains Secret permissions
for creating per-project proxy config Secrets:

```yaml
rules:
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "create", "delete"]
  - apiGroups: [""]
    resources: ["pods/log"]
    verbs: ["get"]
  - apiGroups: [""] # NEW
    resources: ["secrets"]
    verbs: ["create", "update", "delete"]
```

**Updated updater pod template (`_updater.tpl`)** — when `credentialProxy.enabled`:

- Adds proxy sidecar container (image, port 1080, proxy config Secret volume mount, custom SSL cert mount)
- Adds init container to install proxy CA cert and copy trust store to shared volume
- Adds volumes: `proxy-config` (per-project Secret), `proxy-ca` (CA Secret), `ssl-trust-store` (emptyDir)
- Removes credentials `secretRef` from updater container's `envFrom`
- Removes registry credentials `secretRef` from updater container's `envFrom`
- Adds proxy env vars to updater container
- Moves custom SSL cert mount from updater to proxy sidecar

### Proxy Config Secret Lifecycle

Proxy config Kubernetes Secrets follow a **"sync once, use many times"** pattern, matching how project
configurations are already managed. Secrets are per-project and synced at configuration sync time, not
created per-job.

**Secret per project:** Each project gets a long-lived Secret named `dependabot-proxy-config-<project-id>`
containing the proxy config JSON (`all_credentials` + `ca` reference).

**Sync points (existing config sync hooks, extended):**

- `State::ProjectConfigurationSyncJob` — periodic sync (every day or 3 hours)
- `Dependabot::Projects::Creator.call` — project creation/update
- `ServiceMode::Runner#sync_config` — pre-update sync in non-integrated mode
- UI sync button

After each config sync that updates a `Configuration` record, a new step creates or updates the
corresponding K8s proxy config Secret with the assembled credentials for that project:

- Global GitLab token (or per-project token if set)
- Global GitHub token
- All registry credentials for that project (env vars resolved at sync time)

**CA keypair lifecycle:** A single CA keypair is generated at deploy time via the post-deploy `background_tasks`
container and stored in a Kubernetes Secret (`dependabot-proxy-ca`). All proxy config Secrets reference this
CA. The CA is rotated on each deploy.

**At update run time, the runner only needs to:**

1. Reference the pre-existing `dependabot-proxy-config-<project-id>` Secret in the pod spec
2. Reference the `dependabot-proxy-ca` Secret for the CA cert
3. Create the pod — no Secret creation or deletion

**Cleanup:** When a project is deleted, the corresponding proxy config Secret is deleted via the existing
project deletion flow.

### Why Not Per-Job Secrets

Creating short-lived Secret objects per job is not a common Kubernetes practice. Secrets are designed as
relatively static configuration. Per-job creation would add unnecessary API server load, RBAC complexity, and
orphaned-resource risk on crashes. The per-project approach matches Kubernetes conventions and scales to
thousands of concurrent update jobs.

## Standalone Mode (GitLab CI)

### Architecture (Implemented)

In standalone mode, the core image (`andrcuns/dependabot-gitlab`) runs the rake task which delegates to
`Container::Orchestrator`. The orchestrator builds the proxy configuration and passes it to the same
`Compose::Runner` + `Compose::Proxy` concern used in service mode.

The standalone rake task (`dependabot:update`) checks `AppConfig.app_component`:

- If `"updater"` — runs the update in-process (this is the updater container itself)
- Otherwise — delegates to `Container::Orchestrator.call(...)` which orchestrates via Compose

This means standalone mode reuses the exact same compose integration as service mode. The proxy container
and updater container run inside DinD, orchestrated by the core image.

### CI Template

The CI job uses the core image with a DinD service:

```yaml
.dependabot-gitlab:
  image:
    name: $[[ inputs.dependabot_gitlab_image ]]:$[[ inputs.dependabot_gitlab_version ]]
    entrypoint: [""]
  services:
    - name: docker:dind
      alias: docker
  variables:
    DOCKER_HOST: tcp://docker:2376
    DOCKER_TLS_CERTDIR: /certs
    DOCKER_CERT_PATH: /certs/client
    DOCKER_TLS_VERIFY: "1"
    SETTINGS__DEPLOY_MODE: compose
    SETTINGS__CREDENTIAL_PROXY_ENABLED: "true"
    SETTINGS__UPDATER_IMAGE_PATTERN: "<ecosystem-image-pattern>"
  script:
    - cd /home/dependabot/app
    - bundle exec rake "dependabot:update[...]"
```

## Components

### Implemented

| File                                                  | Type         | Description                                                                                                               |
| ----------------------------------------------------- | ------------ | ------------------------------------------------------------------------------------------------------------------------- |
| `app/services/dependabot/proxy/context.rb`            | Service      | Generates CA keypair, builds proxy config JSON, returns `Proxy::Config`                                                   |
| `app/value_objects/dependabot/proxy/config.rb`        | Value Object | Immutable holder for `proxy_image`, `ca_cert`, `ca_key`, `config_json`, `custom_cert` (all raw PEM/JSON)                  |
| `app/services/dependabot/proxy/log_parser.rb`         | Service      | Parses proxy container log output into structured entries                                                                 |
| `app/services/container/compose/proxy.rb`             | Concern      | Prepended onto `Runner` — adds proxy service to compose, handles env filtering, port allocation, teardown, log collection |
| `app/services/container/compose/runner.rb`            | Service      | Base compose runner — loads template, builds updater service, executes compose run. Prepends `Proxy` when enabled         |
| `app/services/container/orchestrator.rb`              | Service      | Standalone mode orchestrator — builds proxy config from project credentials, delegates to `Compose::Runner`               |
| `app/services/container/service_mode/orchestrator.rb` | Concern      | Service mode orchestrator — same logic but reads from `Project` model with per-project token support                      |
| `app/services/concerns/cert_wrapper.rb`               | Concern      | Installs proxy CA cert (when proxy enabled) or custom cert (when disabled) via `update-ca-certificates`                   |
| `app/services/concerns/shell_command.rb`              | Concern      | Shell command execution via `Open3.popen3` with stdin piping, output streaming, and error handling                        |
| `app/models/registries.rb`                            | Model        | `secret_env_var_names` method returns env var names from `${{VAR}}` patterns across all registries                        |

### Changes to Existing Components

| Component                          | Change                                                                                                                                                                                                             |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `Container::Compose::Runner`       | Prepends `Proxy` concern when `credential_proxy_enabled?`. Base class handles non-proxy compose logic. Proxy concern overrides `compose_conf`, `updater_service`, `cert_env_vars`, `pull_images`, `run_teardown!`. |
| `CertWrapper`                      | Branches on `credential_proxy_enabled?` — installs `PROXY_CA_CERT` (proxy mode) or `CUSTOM_CA_CERT` (standard mode)                                                                                                |
| `Registries`                       | New `#secret_env_var_names` method collecting all `${{VAR}}` env var names across registries                                                                                                                       |
| `config/configs/updater_config.rb` | New attributes: `credential_proxy_enabled` (boolean), `print_proxy_logs` (boolean), `proxy_image` (string)                                                                                                         |
| `lib/tasks/dependabot.rake`        | Standalone `dependabot:update` checks `app_component` — delegates to `Container::Orchestrator` when not the updater                                                                                                |
| `ShellCommand`                     | Fixed double-read bug on stderr IO stream                                                                                                                                                                          |

### Not Implemented (Planned)

| Component                                     | Phase   | Description                                                           |
| --------------------------------------------- | ------- | --------------------------------------------------------------------- |
| `Container::Kubernetes::Runner` proxy support | Phase 3 | Pod spec augmentation with proxy sidecar container                    |
| Helm chart changes                            | Phase 3 | `credentialProxy` values, NetworkPolicy, RBAC, updated `_updater.tpl` |
| K8s proxy config Secret sync                  | Phase 3 | Per-project Secret creation/update at config sync time                |
| Post-deploy CA keypair generation             | Phase 3 | Background task to generate and store CA Secret for K8s               |

## Configuration

### Environment Variables (Compose & Standalone Modes)

| Variable                             | Default                            | Description                               |
| ------------------------------------ | ---------------------------------- | ----------------------------------------- |
| `SETTINGS__CREDENTIAL_PROXY_ENABLED` | `false`                            | Enable credential proxy mode              |
| `SETTINGS__PROXY_IMAGE`              | `andrcuns/dependabot-proxy:latest` | Proxy Docker image                        |
| `SETTINGS__PRINT_PROXY_LOGS`         | `false`                            | Log proxy output at info level (vs debug) |

### Helm Values (Kubernetes Mode — Planned)

```yaml
credentialProxy:
  enabled: false # Enable credential proxy mode
  image: andrcuns/dependabot-proxy:latest # Proxy Docker image
  imagePullPolicy: IfNotPresent # Image pull policy for proxy
  resources: {} # Resource requests/limits for proxy sidecar
```

## Testing

### Implemented Specs

| Test File                                           | Examples | Coverage                                                                                                        |
| --------------------------------------------------- | -------- | --------------------------------------------------------------------------------------------------------------- |
| `spec/services/dependabot/proxy/context_spec.rb`    | 13       | CA generation, config JSON assembly, custom cert handling                                                       |
| `spec/services/dependabot/proxy/log_parser_spec.rb` | 8        | Log parsing, timestamp extraction, blank/malformed input                                                        |
| `spec/services/container/compose/runner_spec.rb`    | 5        | Non-proxy compose runner (command execution, env vars, cert, pull, failure)                                     |
| `spec/services/container/compose/proxy_spec.rb`     | 10       | Proxy concern (service config, env filtering, depends_on, certs, user proxy vars, github token, teardown, logs) |
| `spec/services/container/orchestrator_spec.rb`      | 7        | Standalone orchestrator (proxy config building, deny_vars, SSL cert, deploy modes)                              |
| `spec/services/concerns/cert_wrapper_spec.rb`       | 7        | Proxy CA cert install, custom cert install, mode branching                                                      |
| `spec/models/registries_spec.rb`                    | 6        | Secret env var name extraction from `${{VAR}}` patterns                                                         |

### Backward Compatibility

All existing tests pass unchanged with `credential_proxy_enabled: false` (the default).

## Migration & Rollout

### Phase 1: Core Infrastructure (Complete)

Implemented core proxy services:

- `Dependabot::Proxy::Context` — CA keypair generation + config JSON assembly
- `Dependabot::Proxy::Config` — immutable value object (raw PEM types only)
- `Dependabot::Proxy::LogParser` — proxy log parsing
- `Registries#secret_env_var_names` — registry secret env var discovery
- `CertWrapper` — proxy CA cert installation support
- Full test coverage for all components

### Phase 2: Compose Mode (Complete)

Wired proxy into compose runner as a sidecar service:

- `Container::Compose::Proxy` concern — proxy service definition, env filtering, dynamic port, teardown
- `Container::Compose::Runner` refactored — clean base class, prepends `Proxy` when enabled
- `Container::Orchestrator` — standalone mode orchestrator with proxy config/deny_vars
- `Container::ServiceMode::Orchestrator` — service mode orchestrator concern
- `ShellCommand` stderr double-read bug fix
- `UpdaterConfig` — proxy configuration attributes
- Standalone rake task delegation to `Container::Orchestrator`
- Full test coverage, rubocop/reek clean

### Phase 3: Kubernetes Mode (Not Started)

Wire proxy into k8s runner and Helm chart:

- Helm chart: `credentialProxy` values, NetworkPolicy, RBAC, updated `_updater.tpl`
- Post-deploy task for CA keypair Secret
- Config sync hook for per-project proxy config Secrets
- Runner references pre-existing Secrets
- `CertWrapper` skip in proxy mode

### Phase 4: Documentation & Rollout

- Update SSL certificate docs
- Add proxy configuration docs for all three modes
- Changelog entry
- Compose default remains `false` — opt-in via flag

### Rollback

- **Compose/Standalone**: Disable by unsetting `SETTINGS__CREDENTIAL_PROXY_ENABLED`
- **K8s**: Disable via `credentialProxy.enabled: false` in Helm values
- No database migrations involved
- K8s: orphaned Secrets and NetworkPolicy cleaned up by Helm when flag is off
- Compose: no persistent state to clean up

## Discoveries & Decisions

Key architectural decisions made during implementation:

1. **No network isolation** — The DinD architecture requires `network_mode: "host"` for database connectivity.
   The CLI's dual-network approach was dropped in favor of host networking for both proxy and updater.

2. **Compose service integration over Docker CLI** — Adding the proxy as a compose service (with `depends_on`)
   is simpler and more reliable than managing containers via raw `docker run`/`docker cp` commands. Compose
   handles lifecycle, dependencies, and cleanup.

3. **Denylist over allowlist** — Instead of an explicit allowlist of safe variables, a denylist strips only
   known credential variables. This is more maintainable as new non-credential settings are added.

4. **Base64 encoding at deploy boundary** — `Proxy::Config` holds raw PEM/JSON strings. Base64 encoding
   happens in `Compose::Proxy#base_encode` at compose time. This keeps the value object deploy-agnostic
   (K8s may handle encoding differently).

5. **Dynamic port allocation** — `TCPServer.new("127.0.0.1", 0)` assigns a guaranteed-free port per run,
   solving parallel execution conflicts on shared host network.

6. **Blank GitHub token** — When `SETTINGS__GITHUB_ACCESS_TOKEN` is configured, the updater receives `""`
   (blank string) instead of having it fully stripped. This prevents the updater from skipping GitHub-related
   tasks like vulnerability fetching. The proxy holds and injects the real token.

7. **Proxy concern prepend** — The `Proxy` module is prepended based on `UpdaterConfig.credential_proxy_enabled?`,
   not by inspecting arguments. This keeps the activation mechanism centralized in configuration.

8. **`username` is not a secret** — Kept in stripped credentials. Only auth fields (`token`, `key`, `password`,
   `auth_key`, `public_key_fingerprint`) are treated as secrets.

## File Summary

| File                                                  | Status      | Description                                          |
| ----------------------------------------------------- | ----------- | ---------------------------------------------------- |
| `app/services/dependabot/proxy/context.rb`            | Implemented | CA keypair generation + proxy config JSON assembly   |
| `app/value_objects/dependabot/proxy/config.rb`        | Implemented | Immutable value object for proxy configuration       |
| `app/services/dependabot/proxy/log_parser.rb`         | Implemented | Proxy container log parser                           |
| `app/services/container/compose/proxy.rb`             | Implemented | Proxy concern for compose runner                     |
| `app/services/container/compose/runner.rb`            | Modified    | Base compose runner, prepends Proxy when enabled     |
| `app/services/container/orchestrator.rb`              | Modified    | Standalone mode proxy orchestration                  |
| `app/services/container/service_mode/orchestrator.rb` | Implemented | Service mode proxy orchestration concern             |
| `app/services/concerns/cert_wrapper.rb`               | Modified    | Proxy CA cert installation support                   |
| `app/services/concerns/shell_command.rb`              | Modified    | Fixed stderr double-read bug                         |
| `app/models/registries.rb`                            | Modified    | `secret_env_var_names` method                        |
| `config/configs/updater_config.rb`                    | Modified    | Proxy configuration attributes                       |
| `lib/tasks/dependabot.rake`                           | Modified    | Standalone task delegates to Container::Orchestrator |
| `app/services/container/kubernetes/runner.rb`         | Planned     | Pod spec augmentation with proxy sidecar             |
| `chart/.../values.yaml`                               | Planned     | `credentialProxy` Helm values                        |
| `chart/.../templates/_updater.tpl`                    | Planned     | Proxy sidecar, init container, filtered env          |
| `chart/.../templates/role.yaml`                       | Planned     | Secret RBAC permissions                              |
| `chart/.../templates/networkpolicy-updater.yaml`      | Planned     | NetworkPolicy for updater egress                     |
| `chart/.../templates/configmap.yaml`                  | Planned     | `SETTINGS__CREDENTIAL_PROXY_ENABLED`                 |
| `spec/services/dependabot/proxy/context_spec.rb`      | Implemented | 13 examples                                          |
| `spec/services/dependabot/proxy/log_parser_spec.rb`   | Implemented | 8 examples                                           |
| `spec/services/container/compose/runner_spec.rb`      | Modified    | 5 examples                                           |
| `spec/services/container/compose/proxy_spec.rb`       | Implemented | 10 examples                                          |
| `spec/services/container/orchestrator_spec.rb`        | Modified    | 7 examples                                           |
| `spec/services/concerns/cert_wrapper_spec.rb`         | Implemented | 7 examples                                           |
| `spec/models/registries_spec.rb`                      | Modified    | 6 examples                                           |
