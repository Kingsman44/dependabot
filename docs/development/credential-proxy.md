# Credential Proxy — Design Spec

**Date**: 2026-04-03
**Scope**: Isolate credentials from updater containers using a MITM proxy for Docker Compose, Kubernetes, and Standalone (GitLab CI)
**Approach**: Reuse `ghcr.io/dependabot/proxy` image with worker-managed lifecycle (compose), sidecar injection (k8s), and DinD orchestration (standalone)

## Background

The updater container currently receives all credential environment variables (`SETTINGS__GITLAB_ACCESS_TOKEN`,
`SETTINGS__GITHUB_ACCESS_TOKEN`, `SETTINGS__GITLAB_AUTH_TOKEN`, registry credential env vars) via direct
environment variable inheritance. In Docker Compose mode, the `x-updater` block merges all `SETTINGS__*` vars
from `x-environment` via `<<: *environment_variables`. In Kubernetes mode, the updater pod template includes
`secretRef` entries for the credentials Secret and registries Secret in its `envFrom`.

In Standalone mode (GitLab CI), the updater runs in-process inside a per-ecosystem container image
(`andrcuns/dependabot-gitlab-bundler`, etc.) with credentials passed as CI job environment variables.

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

When proxy mode is enabled, the worker process orchestrates three components per update run (compose) or
configures them in the pod template (k8s). In standalone mode (GitLab CI), the proxy is always enabled and
the CI job orchestrates the same components via Docker-in-Docker:

1. **Proxy container** (`ghcr.io/dependabot/proxy`) — holds all credentials in `/config.json`, performs MITM TLS
   interception using a generated CA keypair, connected to both internal and external networks
2. **Updater container** — runs the dependency update, has NO credential env vars, NO direct internet access, all
   HTTP/HTTPS traffic forced through the proxy via `HTTP_PROXY`/`HTTPS_PROXY` env vars
3. **Network isolation** — the updater is placed on an internal-only network (compose/standalone) or restricted by
   a NetworkPolicy (k8s), ensuring it cannot bypass the proxy

### What the Updater Loses

- `SETTINGS__GITLAB_ACCESS_TOKEN`
- `SETTINGS__GITHUB_ACCESS_TOKEN`
- `SETTINGS__GITLAB_AUTH_TOKEN`
- Registry credential env vars (any `${{ENV_VAR}}` references from registries config)

### What the Updater Keeps

- `SECRET_KEY_BASE` — required for Rails boot and encrypted attribute decryption
- Database connection variables (`DB_HOST`, `DB_PORT`, `DB_PASSWORD`, etc.) — compose/k8s only, not
  forwarded in standalone (NullDB adapter)
- Non-credential `SETTINGS__*` vars (`SETTINGS__GITLAB_URL`, `SETTINGS__LOG_LEVEL`, etc.)
- `SETTINGS__APP_COMPONENT`, `SETTINGS__METRICS`

### What the Updater Gains

- `http_proxy` / `HTTP_PROXY` → `http://<proxy-ip>:1080`
- `https_proxy` / `HTTPS_PROXY` → `http://<proxy-ip>:1080`
- `no_proxy` / `NO_PROXY` → database host and other internal services
- `SSL_CERT_FILE` → `/etc/ssl/certs/ca-certificates.crt` (system trust store with proxy CA)
- `NODE_EXTRA_CA_CERTS` → same path (for Node.js ecosystem compatibility)
- Proxy CA certificate installed via `update-ca-certificates`

### Credential Flow

```
Worker (GoodJob)
  |
  |-- CaCertificate.call
  |     → {cert: PEM, key: PEM}
  |
  |-- Credentials.proxy_credentials(project)
  |     → [{type: "git_source", host: "gitlab.com", username: "x-access-token", password: "actual-token"}, ...]
  |
  |-- Proxy config JSON assembled
  |     → {all_credentials: [...], ca: {cert: PEM, key: PEM}}
  |
  |-- CredentialFilter.call(environment, proxy_url:)
  |     → Filtered env vars (secrets removed, proxy vars added)
  |
  |-- Proxy container started with /config.json
  |-- Updater container started with filtered env + proxy CA cert
  |
  |-- Updater makes HTTP request to registry.example.com
  |     → Request goes to proxy at http://<proxy-ip>:1080
  |     → Proxy matches host against credentials
  |     → Proxy injects auth header
  |     → Proxy forwards to real server
  |     → Response returned to updater
```

## SSL Certificate Handling

### Current State

Custom SSL certificates (for self-hosted GitLab instances) are mounted directly into the updater container.
The `CertWrapper` concern (`app/services/concerns/cert_wrapper.rb`) copies the cert to
`/usr/local/share/ca-certificates/` and runs `update-ca-certificates` inside the updater before the update
process starts. In Compose mode, the cert file is bind-mounted into the updater container by
`Container::Compose::Runner`. In k8s mode, it is mounted via a Secret volume in the pod template.

### With Proxy

Custom SSL certificates move to the **proxy container**, since the proxy is now the component making outgoing
TLS connections to GitLab and registries.

- The custom cert is bind-mounted into the proxy at `/usr/local/share/ca-certificates/custom-ca-cert.crt`
- The proxy runs `update-ca-certificates` on startup (part of its entrypoint:
  `update-ca-certificates && /dependabot-proxy`)
- The updater receives only the **proxy's generated CA cert** (public part) for trusting the proxy's MITM
  certificates
- `CertWrapper` is skipped when proxy mode is enabled

```
Custom cert (self-hosted GitLab)     Generated CA (per-run or per-deploy)
        |                                    |
        v                                    |
  Proxy container                            |
  - custom cert mounted                      |
  - update-ca-certificates                   |
  - trusts real servers                      |
        |                                    v
        |                             Updater container
        |                             - proxy CA cert only
        |                             - update-ca-certificates
        |                             - trusts proxy
        |                                    |
        +<------- all traffic ---------------+
        |
        v
  Real servers (GitLab, registries)
```

## Compose Mode

### Orchestration Sequence

The `Container::Compose::Runner#call` method, when proxy is enabled, replaces `docker compose -f - run` with
direct Docker CLI commands for finer control over networks and multiple containers:

1. Pull images (proxy + updater) if configured
2. Create internal Docker network `dependabot-internal-<sha>` (with `--internal` flag, no external routing)
3. Create external Docker network `dependabot-external-<sha>` (standard bridge)
4. Generate CA keypair via `CaCertificate.call`
5. Assemble proxy credentials via `Credentials.proxy_credentials(project)`
6. Start proxy container:
   - Connected to both networks
   - `/config.json` with credentials + CA written via `docker cp`
   - Custom SSL cert bind-mounted if present (`SSL_CERT_FILE` path)
   - Entrypoint: `update-ca-certificates && /dependabot-proxy`
7. Get proxy container IP on internal network → proxy URL (`http://<ip>:1080`)
8. Start updater container:
   - Connected to internal network only (replaces current `network_mode: "host"`)
   - Filtered environment (no credential vars, proxy vars added)
   - CA cert copied in via `docker cp` to `/usr/local/share/ca-certificates/dbot-ca.crt`
   - `update-ca-certificates` run before the rake task
9. Wait for updater to complete
10. Cleanup (always, via `ensure`):
    - Stop and remove updater container
    - Stop and remove proxy container
    - Remove both networks
    - Each step independent; failures logged but don't mask original error

### Docker CLI Approach

The implementation uses Docker CLI commands (`docker network create`, `docker run`, `docker cp`, etc.) rather
than a Ruby Docker API gem, staying consistent with the current pattern of shelling out to Docker. The worker
already has the `docker` CLI available via `DOCKER_HOST=tcp://docker:2376` (DinD service).

### DinD Considerations

All Docker operations happen inside the Docker-in-Docker daemon:

- Networks are internal to DinD
- The custom SSL cert at `/etc/ssl/custom/tls-ca-bundle.pem` is available inside DinD (volume-mounted in the
  `docker` service definition in `docker-compose.yml`)
- The proxy container can bind-mount the same cert path since it exists inside DinD's filesystem

### Environment Variable Filtering

The `CredentialFilter` uses an explicit allowlist approach for determining which environment variables are
forwarded to the updater container. This applies to both Compose and Standalone modes.

**Allowlist (safe configuration forwarded to updater):**

- `RAILS_ENV`
- `SETTINGS__GITLAB_URL`, `SETTINGS__DEPENDABOT_URL`
- `SETTINGS__LOG_LEVEL`, `SETTINGS__LOG_COLOR`, `SETTINGS__LOG_STDOUT`
- `SETTINGS__COMMANDS_PREFIX`, `SETTINGS__APP_COMPONENT`
- `SETTINGS__STANDALONE`, `SETTINGS__CREATE_PROJECT_HOOK`, `SETTINGS__DEPLOY_MODE`
- `SETTINGS__DRY_RUN`
- `SETTINGS__CONFIG_FILENAME`, `SETTINGS__CONFIG_BRANCH`, `SETTINGS__CONFIG_BASE_FILENAME`,
  `SETTINGS__CONFIG_LOCAL_FILENAME`
- `SETTINGS__GITLAB_API_MAX_RETRY`, `SETTINGS__GITLAB_API_MAX_RETRY_INTERVAL`
- `SETTINGS__METRICS` (forced `false`)
- `PACKAGE_MANAGER`
- `SECRET_KEY_BASE` — required for Rails boot
- `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_NAME`, `DB_PASSWORD`, `RAILS_MAX_THREADS` (compose only — not
  needed in standalone where NullDB is used)

**Blocked (credentials — routed to proxy only):**

- `SETTINGS__GITLAB_ACCESS_TOKEN`
- `SETTINGS__GITHUB_ACCESS_TOKEN`
- `SETTINGS__GITLAB_AUTH_TOKEN`
- `SENTRY_DSN`
- Any env vars referenced by registry `${{VAR}}` patterns

**Added (proxy):**

- `http_proxy` / `HTTP_PROXY` → `http://<proxy-ip>:1080`
- `https_proxy` / `HTTPS_PROXY` → `http://<proxy-ip>:1080`
- `no_proxy` / `NO_PROXY` → `host.docker.internal,<db-host>` (compose) or empty (standalone)
- `SSL_CERT_FILE` → `/etc/ssl/certs/ca-certificates.crt`
- `NODE_EXTRA_CA_CERTS` → `/etc/ssl/certs/ca-certificates.crt`

## Kubernetes Mode

### Sidecar Architecture

In Kubernetes, the proxy runs as a **sidecar container** in the same pod as the updater. Since containers in a
pod share a network namespace, the updater reaches the proxy at `localhost:1080`.

Network isolation is enforced via a **NetworkPolicy** instead of Docker networks.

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

### Breaking Change

In standalone mode, the credential proxy is **always enabled** — there is no feature flag. This is a
breaking change released with a major version bump. Maintaining a conditional toggle in CI templates adds
significant complexity (conditional services, conditional images, conditional scripts) for minimal benefit.
Users upgrading to the new major version get proxy-based credential isolation automatically.

### Architecture Change

The CI job's role changes from "run the updater in-process" to "orchestrate containers via DinD":

| Aspect              | Current (no proxy)                                    | With proxy                                                         |
| ------------------- | ----------------------------------------------------- | ------------------------------------------------------------------ |
| **CI job image**    | Per-ecosystem (`-bundler`, `-npm`, etc.)              | Core image (`andrcuns/dependabot-gitlab`)                          |
| **DinD service**    | None                                                  | `docker:dind`                                                      |
| **Execution**       | In-process rake task                                  | Docker CLI orchestration via DinD                                  |
| **Updater runs in** | CI job process                                        | Separate container (ecosystem image) inside DinD                   |
| **Credentials**     | CI job environment variables (accessible to all code) | Proxy container only; updater gets allowlisted non-credential vars |

The core image (`andrcuns/dependabot-gitlab`) already has the Docker CLI installed (via `Dockerfile.core`),
so no image changes are needed. The ecosystem images (`Dockerfile.ecosystem`) serve as the updater container
image, pulled and run inside DinD by the orchestrator.

### CI Template Changes

The `dependabot-standalone` CI component template (`.dependabot-gitlab` job definition) changes to:

```yaml
.dependabot-gitlab:
  image:
    name: $[[ inputs.dependabot_gitlab_image ]]:$[[ inputs.dependabot_gitlab_version ]]
    entrypoint: [""]
  services:
    - name: docker:dind
      alias: docker
  stage: $[[ inputs.stage_name ]]
  variables:
    GIT_STRATEGY: none
    DOCKER_HOST: tcp://docker:2376
    DOCKER_TLS_CERTDIR: /certs
    DOCKER_CERT_PATH: /certs/client
    DOCKER_TLS_VERIFY: "1"
    RAILS_ENV: standalone
    SECRET_KEY_BASE: key
    PACKAGE_MANAGER: $CI_JOB_NAME
    SETTINGS__GITLAB_URL: $CI_SERVER_URL
    SETTINGS__LOG_COLOR: $[[ inputs.log_color ]]
    SETTINGS__LOG_LEVEL: $[[ inputs.log_level ]]
    SETTINGS__GITLAB_ACCESS_TOKEN: $[[ inputs.gitlab_access_token ]]
    SETTINGS__GITHUB_ACCESS_TOKEN: $[[ inputs.github_access_token ]]
    SETTINGS__UPDATER_IMAGE: >-
      $[[ inputs.dependabot_gitlab_image ]]$[[ inputs.image_registry_separator ]]${CI_JOB_NAME}:$[[ inputs.dependabot_gitlab_version ]]
    SSL_CERT_FILE: $[[ inputs.gitlab_ssl_cert_file ]]
  script:
    - '[ -z "${SSL_CERT_FILE}" ] && unset SSL_CERT_FILE || true'
    - cd /home/dependabot/app
    - if [ -z "${DEPENDENCY}" ]; then
      bundle exec rake "dependabot:update[${PROJECT_PATH:-$CI_PROJECT_PATH},${PACKAGE_MANAGER?},${DIRECTORY},${CONFIG_ENTRY_NAME}]";
      else
      bundle exec rake "dependabot:update_single_dependency[${DEPENDENCY},${PROJECT_PATH:-$CI_PROJECT_PATH},${PACKAGE_MANAGER?},${DIRECTORY},${FORCE_RECREATE}]";
      fi
```

Key differences from current template:

- **Image**: Core image (`andrcuns/dependabot-gitlab:version`) instead of per-ecosystem
  (`andrcuns/dependabot-gitlab-bundler:version`). The core image has Docker CLI.
- **Services**: `docker:dind` added for Docker daemon access
- **Docker variables**: `DOCKER_HOST`, `DOCKER_TLS_CERTDIR`, `DOCKER_CERT_PATH`, `DOCKER_TLS_VERIFY` added
- **`SETTINGS__UPDATER_IMAGE`**: New variable telling the `Standalone::Runner` which ecosystem image to pull
  and run as the updater container. Constructed from the same inputs used previously for the job image.
- **Script**: Unchanged — same rake task entry point. The code path branches internally based on
  `AppConfig.standalone?` to use `Container::Standalone::Runner`.

### Orchestration Sequence (`Container::Standalone::Runner`)

The standalone rake task (`dependabot:update`) detects standalone mode and delegates to
`Container::Standalone::Runner` instead of running in-process:

```
rake dependabot:update[project, bundler, /, ]
  │
  └── Container::Standalone::Runner.call(...)
        │
        1. Pull images (proxy + updater via SETTINGS__UPDATER_IMAGE)
        2. Create internal Docker network (--internal, no external routing)
        3. Create external Docker network (standard bridge)
        4. Generate CA keypair via CaCertificate.call
        5. Assemble proxy credentials via Credentials.proxy_credentials
        6. Start proxy container:
           - Connected to both networks
           - /config.json with credentials + CA via docker cp
           - Custom SSL cert bind-mounted if present
           - Entrypoint: update-ca-certificates && /dependabot-proxy
        7. Get proxy container IP on internal network → proxy URL
        8. Start updater container (SETTINGS__UPDATER_IMAGE):
           - Internal network only
           - Explicit env var allowlist (no credentials, proxy vars added)
           - CA cert copied in via docker cp
           - update-ca-certificates run before the rake task
           - Runs: bundle exec rake dependabot:update[project, ecosystem, dir, config]
        9. Stream updater logs, wait for completion
       10. Cleanup (ensure): stop/remove containers, remove networks
```

Steps 1-10 reuse the same `NetworkIsolation`, `CaCertificate`, `Proxy`, and `CredentialFilter` services
designed for Compose mode. The `Standalone::Runner` is a simplified variant of the Compose proxy
orchestration that:

- Reads env vars from the current process (`ENV`) and applies the explicit allowlist via `CredentialFilter`
  instead of reading from `docker-compose.yml`
- Uses the `SETTINGS__UPDATER_IMAGE` env var for the updater image instead of `updater_image_pattern`
- Does not forward database variables (NullDB adapter in standalone — no database)
- Does not need `DOCKER_HOST` redirection (DinD is available directly as the CI service)

### Integration Point

In the standalone rake task, `Job::Triggers::DependencyUpdate` delegates to `Container::Standalone::Runner`
instead of running `Dependabot::Update::Runner.call(...)` in-process. The `Standalone::Runner` inherits from
`Container::Base` and receives the same `package_ecosystem`, `task_name`, `project_name`, and `task_args`
parameters as the Compose and K8s runners.

### DinD Considerations

- The `docker:dind` service provides a Docker daemon accessible at `tcp://docker:2376` with TLS
- Docker networks created inside DinD are isolated to the DinD daemon
- The CI job container shares `/certs` with the DinD service for TLS client authentication
- Custom SSL certificates (`SSL_CERT_FILE`) from the CI job environment must be copied into DinD's
  filesystem (via `docker cp` to a helper container or bind-mounted volume) so the proxy container can
  mount them

## New Components

### `app/services/container/ca_certificate.rb`

Generates a per-run (compose) or per-deploy (k8s) CA keypair:

- RSA 2048-bit key
- Self-signed CA certificate (subject: "Dependabot Proxy CA", short-lived expiry)
- Returns PEM-encoded cert and key strings

### `app/services/container/credential_filter.rb`

Filters environment variables for the updater container:

- Input: full environment variable hash, proxy URL, CA cert path
- Removes credential-bearing variables
- Adds proxy-specific variables
- Returns sanitized environment hash

### `app/services/container/proxy.rb`

Proxy config assembly and container lifecycle (compose mode):

- Builds proxy config JSON (`all_credentials` array + `ca` struct)
- Creates and starts proxy container via Docker CLI
- Copies config into container via `docker cp`
- Returns proxy URL and CA cert
- Handles cleanup (stop + remove)

### `app/services/container/network_isolation.rb`

Docker network management (compose and standalone modes):

- Creates internal network (no external routing) and external network (bridge)
- Handles cleanup (remove networks)
- Tolerates already-removed networks during cleanup

### `app/services/container/standalone/runner.rb`

Standalone mode orchestrator (GitLab CI with DinD):

- Inherits from `Container::Base`
- Orchestrates proxy + updater containers via Docker CLI commands through DinD
- Reads environment from current process (`ENV`), applies explicit allowlist via `CredentialFilter`
- Uses `SETTINGS__UPDATER_IMAGE` for the ecosystem container image
- Reuses `NetworkIsolation`, `CaCertificate`, `Proxy`, and `CredentialFilter` services
- Streams updater container logs to stdout for CI job visibility
- Cleanup via `ensure` block (containers, networks)

## Changes to Existing Components

| Component                            | Change                                                                                                                                              |
| ------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| `Container::Compose::Runner`         | When proxy enabled: orchestrates networks + proxy + updater via Docker CLI instead of `docker compose -f - run`. Filters env vars, injects CA cert. |
| `Container::Kubernetes::Runner`      | When proxy enabled: references pre-existing proxy config and CA Secrets in pod spec. No per-run Secret creation.                                    |
| `Credentials`                        | New `#proxy_credentials` method returning credentials in proxy config format. Existing `#call` unchanged.                                           |
| `CertWrapper`                        | Skipped when proxy mode enabled (proxy handles custom SSL certs).                                                                                   |
| `State::ProjectConfigurationSyncJob` | When proxy enabled and k8s mode: creates/updates per-project proxy config K8s Secret after config sync.                                             |
| `Dependabot::Projects::Creator`      | When proxy enabled and k8s mode: triggers proxy config Secret sync after project save.                                                              |
| `config/configs/updater_config.rb`   | New attributes: `credential_proxy_enabled` (boolean), `proxy_image` (string), `updater_image` (string).                                             |
| `lib/tasks/dependabot.rake`          | Standalone `dependabot:update` task delegates to `Container::Standalone::Runner` instead of running in-process.                                     |
| `Job::Triggers::DependencyUpdate`    | Standalone mode: delegates to `Container::Standalone::Runner.call(...)` instead of `Update::Runner.call(...)`.                                      |

### Helm Chart Changes

| Resource                               | Change                                                                      |
| -------------------------------------- | --------------------------------------------------------------------------- |
| `values.yaml`                          | New `credentialProxy` section (enabled, image, imagePullPolicy, resources). |
| `templates/_updater.tpl`               | Conditional proxy sidecar, init container, volumes, filtered env vars.      |
| `templates/role.yaml`                  | Conditional Secret create/update/delete permissions.                        |
| `templates/networkpolicy-updater.yaml` | New template, created when `credentialProxy.enabled`.                       |
| `templates/configmap.yaml`             | `SETTINGS__CREDENTIAL_PROXY_ENABLED` from values.                           |

## Configuration

### Environment Variables (Compose Mode)

| Variable                             | Default                           | Description                  |
| ------------------------------------ | --------------------------------- | ---------------------------- |
| `SETTINGS__CREDENTIAL_PROXY_ENABLED` | `false`                           | Enable credential proxy mode |
| `SETTINGS__PROXY_IMAGE`              | `ghcr.io/dependabot/proxy:latest` | Proxy Docker image           |

### Environment Variables (Standalone Mode)

In standalone mode, the proxy is always enabled — no feature flag.

| Variable                  | Default                           | Description                                        |
| ------------------------- | --------------------------------- | -------------------------------------------------- |
| `SETTINGS__PROXY_IMAGE`   | `ghcr.io/dependabot/proxy:latest` | Proxy Docker image                                 |
| `SETTINGS__UPDATER_IMAGE` | (set by CI template)              | Ecosystem updater image (e.g., `-bundler:version`) |

### Helm Values (Kubernetes Mode)

```yaml
credentialProxy:
  enabled: false # Enable credential proxy mode
  image: ghcr.io/dependabot/proxy:latest # Proxy Docker image
  imagePullPolicy: IfNotPresent # Image pull policy for proxy
  resources: {} # Resource requests/limits for proxy sidecar
```

## Testing Strategy

### Unit Tests

| Test File                                           | Coverage                                                                        |
| --------------------------------------------------- | ------------------------------------------------------------------------------- |
| `spec/services/container/ca_certificate_spec.rb`    | CA keypair generation, valid certificate, PEM encoding                          |
| `spec/services/container/credential_filter_spec.rb` | Credential removal, proxy var injection, kept vars, registry var removal        |
| `spec/services/container/proxy_spec.rb`             | Config JSON assembly, per-project tokens, registry credentials, GitHub optional |
| `spec/services/container/network_isolation_spec.rb` | Network creation/cleanup, internal flag, error tolerance                        |

### Extended Runner Tests

| Test File                                           | Coverage                                                                                                                         |
| --------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| `spec/services/container/compose/runner_spec.rb`    | Proxy disabled: unchanged. Proxy enabled: full orchestration sequence, env filtering, cert handling, cleanup on success/failure. |
| `spec/services/container/kubernetes/runner_spec.rb` | Proxy disabled: unchanged. Proxy enabled: sidecar in pod spec, Secret references, env filtering, no per-run Secret creation.     |
| `spec/services/container/standalone/runner_spec.rb` | Full orchestration sequence: DinD setup, network creation, proxy/updater lifecycle, env allowlist, cleanup on success/failure.   |

### Config Sync Tests

| Test File                                                | Coverage                                           |
| -------------------------------------------------------- | -------------------------------------------------- |
| `spec/jobs/state/project_configuration_sync_job_spec.rb` | K8s proxy Secret creation/update after config sync |
| `spec/services/dependabot/projects/creator_spec.rb`      | K8s proxy Secret sync after project save           |

### Backward Compatibility

All existing tests pass unchanged with `credential_proxy_enabled: false` (the default).

## Migration & Rollout

### Phase 1: Core Infrastructure

Implement new services without wiring into runners:

- `Container::CaCertificate`
- `Container::CredentialFilter`
- `Container::Proxy` (config assembly only)
- Full test coverage

### Phase 2: Compose Mode

Wire proxy into `Container::Compose::Runner`:

- `Container::NetworkIsolation`
- Proxy container lifecycle via Docker CLI
- Updater container changes (network, filtered env, CA cert, `update-ca-certificates`)
- `CertWrapper` skip in proxy mode
- Gated behind `credential_proxy_enabled`

### Phase 3: Kubernetes Mode

Wire proxy into k8s runner and Helm chart:

- Helm chart: `credentialProxy` values, NetworkPolicy, RBAC, updated `_updater.tpl`
- Post-deploy task for CA keypair Secret
- Config sync hook for per-project proxy config Secrets
- Runner references pre-existing Secrets
- `CertWrapper` skip in proxy mode

### Phase 4: Standalone Mode (Breaking Change)

Wire proxy into standalone mode as a mandatory feature:

- `Container::Standalone::Runner` — orchestrates proxy + updater via DinD
- Update CI component template (`dependabot-standalone/templates/template.yml`):
  core image, DinD service, Docker variables, `SETTINGS__UPDATER_IMAGE`
- Integration in `Job::Triggers::DependencyUpdate` to delegate to `Standalone::Runner`
- Released as a major version bump (breaking change — no feature flag)

### Phase 5: Documentation & Rollout

- Update SSL certificate docs
- Add proxy configuration docs for all three modes
- Update standalone README with new CI template requirements
- Changelog entry noting standalone breaking change
- Compose/K8s default remains `false` — opt-in via flag

### Rollback

- **Compose/K8s**: Disable by unsetting `credential_proxy_enabled` / `credentialProxy.enabled`
- **Standalone**: Rollback by pinning to the previous major version in the CI template
- No database migrations involved
- K8s: orphaned Secrets and NetworkPolicy cleaned up by Helm when flag is off
- Compose: no persistent state to clean up

## File Summary

| File                                                     | Action | Description                                            |
| -------------------------------------------------------- | ------ | ------------------------------------------------------ |
| `app/services/container/ca_certificate.rb`               | Create | RSA 2048-bit CA keypair generation                     |
| `app/services/container/credential_filter.rb`            | Create | Environment variable filtering (allowlist) for updater |
| `app/services/container/proxy.rb`                        | Create | Proxy config assembly and container lifecycle          |
| `app/services/container/network_isolation.rb`            | Create | Docker network management (compose + standalone)       |
| `app/services/container/standalone/runner.rb`            | Create | Standalone mode DinD orchestrator                      |
| `app/services/container/compose/runner.rb`               | Modify | Proxy orchestration when enabled                       |
| `app/services/container/kubernetes/runner.rb`            | Modify | Pod spec augmentation with sidecar                     |
| `app/services/credentials.rb`                            | Modify | Add `#proxy_credentials` method                        |
| `app/services/concerns/cert_wrapper.rb`                  | Modify | Skip when proxy mode enabled                           |
| `app/services/job/triggers/dependency_update.rb`         | Modify | Standalone: delegate to Standalone::Runner             |
| `app/jobs/state/project_configuration_sync_job.rb`       | Modify | K8s proxy Secret sync after config update              |
| `app/services/dependabot/projects/creator.rb`            | Modify | Trigger proxy Secret sync on save                      |
| `config/configs/updater_config.rb`                       | Modify | Add proxy and updater image attributes                 |
| `lib/tasks/dependabot.rake`                              | Modify | Standalone task delegates to container runner          |
| `dependabot-standalone/templates/template.yml`           | Modify | Core image, DinD service, SETTINGS\_\_UPDATER_IMAGE    |
| `chart/.../values.yaml`                                  | Modify | Add `credentialProxy` section                          |
| `chart/.../templates/_updater.tpl`                       | Modify | Proxy sidecar, init container, filtered env            |
| `chart/.../templates/role.yaml`                          | Modify | Secret RBAC permissions                                |
| `chart/.../templates/networkpolicy-updater.yaml`         | Create | NetworkPolicy for updater egress                       |
| `chart/.../templates/configmap.yaml`                     | Modify | `SETTINGS__CREDENTIAL_PROXY_ENABLED`                   |
| `spec/services/container/ca_certificate_spec.rb`         | Create | CA generation tests                                    |
| `spec/services/container/credential_filter_spec.rb`      | Create | Env filtering (allowlist) tests                        |
| `spec/services/container/proxy_spec.rb`                  | Create | Proxy config assembly tests                            |
| `spec/services/container/network_isolation_spec.rb`      | Create | Network management tests                               |
| `spec/services/container/standalone/runner_spec.rb`      | Create | Standalone orchestration tests                         |
| `spec/services/container/compose/runner_spec.rb`         | Modify | Proxy-enabled runner tests                             |
| `spec/services/container/kubernetes/runner_spec.rb`      | Modify | Sidecar pod spec tests                                 |
| `spec/jobs/state/project_configuration_sync_job_spec.rb` | Modify | K8s Secret sync tests                                  |
| `spec/services/dependabot/projects/creator_spec.rb`      | Modify | Proxy Secret trigger tests                             |
