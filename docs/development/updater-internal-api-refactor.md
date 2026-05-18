# Updater Internal API Refactor Design

> **Date**: 2026-05-18
> **Status**: Draft
> **Scope**: Replace custom Rails-in-updater orchestration with official Dependabot updater images calling a Rails-hosted internal API.
> **Release impact**: Breaking major change. The new updater execution path is proxy-only; direct credential injection into updater containers is removed.
> **Generation note**: Generated with OpenAI GPT-5.5 using xhigh thinking level in the pi coding agent.

## Motivation

The current service-mode updater containers are custom `dependabot-gitlab-*` images. They copy the Rails application into
each ecosystem image, then run Rails rake tasks inside the updater container. That keeps `dependabot-gitlab` tightly coupled
to dependabot-core internals such as file fetchers, parsers, update checkers, and file updaters.

The previous CLI migration design (`docs/development/cli-migration-design.md`) solved the same problem by forking the
Dependabot CLI and adding Kubernetes/runtime/result features there. That path is too involved because it requires feature
work in the CLI itself. This design instead follows the upstream updater component model directly:

1. Rails starts an official upstream updater image.
2. The updater receives a job file and an internal API URL.
3. The updater runs dependabot-core's native `FileFetcherCommand` and `UpdateFilesCommand` flow.
4. The updater calls internal API endpoints for `create_pull_request`, `update_dependency_list`, errors, and completion.
5. Rails captures those events and applies GitLab-specific MR actions after the updater exits.

This removes most custom Ruby orchestration from the updater container while keeping GitLab MR policy and persistence in
this application.

## Upstream model summary

Upstream `dependabot-core` already has an `updater/` component. It is explicitly an internal GitHub component that talks
to a private Dependabot Service API, not a public generic API surface ([README](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/README.md#L3-L7)).

Key upstream contracts:

- Runtime configuration is passed through environment variables: `DEPENDABOT_JOB_ID`, `DEPENDABOT_JOB_TOKEN`,
  `DEPENDABOT_API_URL`, `DEPENDABOT_JOB_PATH`, and `DEPENDABOT_REPO_CONTENTS_PATH`
  ([environment.rb](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/lib/dependabot/environment.rb#L11-L36)).
- `bin/update_files.rb` runs `FileFetcherCommand`, then `UpdateFilesCommand`
  ([update_files.rb](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/bin/update_files.rb#L39-L49)).
- `Dependabot::Service` is the output adapter. It forwards updater outcomes to an API client
  ([service.rb](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/lib/dependabot/service.rb#L13-L18)).
- The updater sends HTTP requests to `/update_jobs/:job_id/...` endpoints, including `create_pull_request`,
  `update_pull_request`, `close_pull_request`, `record_update_job_error`, `update_dependency_list`, and
  `mark_as_processed`
  ([api_client.rb](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/lib/dependabot/api_client.rb#L37-L45),
  [update PR](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/lib/dependabot/api_client.rb#L63-L79),
  [mark processed](https://github.com/dependabot/dependabot-core/blob/a79d5316847a153842e93c6a50ddc1b760e5af1d/updater/lib/dependabot/api_client.rb#L201-L209)).
- The official CLI already proves the fake-service pattern: it starts a local HTTP API, decodes updater calls by endpoint
  name, records the output events, and returns success responses
  ([cli server](https://github.com/dependabot/cli/blob/c2aab4ed6a747f3b702bd6600a62237cfa1f5380/internal/server/api.go#L108-L160)).
- The CLI runs official updater images by setting proxy/env/job-path variables and executing
  `bin/run fetch_files && bin/run update_files`
  ([run command mapping](https://github.com/dependabot/cli/blob/c2aab4ed6a747f3b702bd6600a62237cfa1f5380/internal/infra/run.go#L33-L39),
  [updater env](https://github.com/dependabot/cli/blob/c2aab4ed6a747f3b702bd6600a62237cfa1f5380/internal/infra/updater.go#L309-L334)).

## Current architecture

```text
Service mode:

GoodJob worker
  -> Container::Orchestrator
    -> Compose/Kubernetes runner
      -> custom dependabot-gitlab-<ecosystem> image
        -> bundle exec rake dependabot:update[run_id]
          -> Rails code inside updater container
            -> Dependabot::Files::Fetcher
            -> Dependabot::Files::Parser
            -> Dependabot::Update::Checker
            -> Dependabot::Files::Updater
            -> GitLab MR creation/update/cleanup
```

```text
Standalone mode:

rake dependabot:update[project, ecosystem, directory]
  -> Container::Orchestrator
    -> custom dependabot-gitlab-<ecosystem> image
      -> Rails rake task inside updater container
        -> same in-process custom Ruby orchestration
```

Current drawbacks:

- Every ecosystem image includes Rails application code and bundled app gems.
- Direct secret injection into updater containers is still supported when the credential proxy is disabled.
- The app recreates upstream updater orchestration in Ruby instead of using upstream's updater operations.
- Standalone mode uses `nulldb`, so there is no real persistence for DB-backed event capture today.

## Proposed architecture

### Service mode

```text
GoodJob worker
  -> creates Update::Run + updater job token
  -> builds upstream-compatible job payload
  -> starts official ghcr.io/dependabot/dependabot-updater-<ecosystem> image
       env:
         DEPENDABOT_API_URL=http://web:3000/dependabot_internal
         DEPENDABOT_JOB_ID=<update_run.id>
         DEPENDABOT_JOB_TOKEN=<scoped token>
         DEPENDABOT_JOB_PATH=/tmp/dependabot-job.json
         DEPENDABOT_REPO_CONTENTS_PATH=/home/dependabot/dependabot-updater/repo
         http_proxy/https_proxy=http://localhost:<proxy port>
       command:
         install proxy CA
         fetch job payload from Rails
         bin/run fetch_files
         bin/run update_files

Official updater image
  -> fetches/parses/checks/updates through upstream dependabot-core updater
  -> POST/PATCH events to Rails internal API

Rails internal API
  -> authenticates job token
  -> stores events in Postgres-backed UpdaterEvent records

Worker after container exit
  -> ResultProcessor loads ordered events
  -> creates/updates/closes GitLab MRs
  -> persists run logs, failures, status, dependency file list, MR associations
```

### Standalone mode

Standalone must remain a stateless CLI-like flow for GitLab CI, but the upstream updater still needs an HTTP API target.
The design uses a **local ephemeral SQLite event store** plus a local internal API server started by the standalone
orchestrator.

```text
rake dependabot:update[project, ecosystem, directory]
  -> standalone orchestrator builds config from repository
  -> creates local run UUID + scoped token
  -> creates ephemeral SQLite event store under tmp/cache or Dir.tmpdir
  -> starts local internal API server in the orchestrator process
  -> starts official updater image with DEPENDABOT_API_URL=http://host.docker.internal:<port>
  -> updater POSTs events to the local API
  -> local API stores events in SQLite
  -> orchestrator waits for updater exit
  -> ResultProcessor reads SQLite events and performs GitLab MR operations
  -> SQLite DB is deleted by default at end of run
```

This preserves standalone's external statelessness: there is no long-lived service database, no UI state, and no background
job persistence. SQLite is only a per-run event spool and optional debug artifact.

## Major design decisions

### 1. Proxy-only updater execution

The new upstream-image execution mode always uses a credential proxy sidecar/container. Direct credential injection into
updater containers is removed.

Rationale:

- Updater containers run package manager code and install scripts. Giving them raw GitLab/GitHub/registry secrets is not
  acceptable for the new architecture.
- Upstream CLI architecture assumes credentials are held by a proxy and only metadata is passed to the updater.
- This is a breaking major release, so insecure legacy compatibility does not need to be retained.

Implications:

- `SETTINGS__CREDENTIAL_PROXY_ENABLED=false` is removed or ignored in upstream-image mode.
- `CredentialsConfig` no longer needs updater-container secret exceptions.
- Job payloads include `credentials-metadata` without secret values.
- Proxy config receives full Git source and registry credentials.
- The official updater image receives proxy env vars and proxy CA only.

### 2. Rails internal API, not CLI fork

We do not fork `dependabot/cli` for Kubernetes or JSON output. Instead, Rails implements the small internal service API
that upstream updater already calls.

Rationale:

- Avoids implementing Kubernetes runtime, JSON output, and GitLab token injection in CLI.
- Uses the same conceptual model as CLI's fake API server.
- Lets existing Compose/K8s runner abstractions evolve incrementally.
- Keeps GitLab MR policy and persistence in Rails where it already lives.

### 3. Event capture is append-only and side-effect-light

Internal API endpoints should validate auth and append events. They should not create GitLab branches or MRs inline.

Rationale:

- Updater expects quick HTTP responses.
- GitLab operations can be slow, rate-limited, or policy-heavy.
- Ordered event capture gives one place to handle retries, limits, and run status.
- Crash recovery is clearer: persisted service-mode events can be replayed by run ID.

### 4. Two event store implementations

Use a small interface rather than coupling all capture code to `Update::Run` records:

```ruby
module Dependabot
  module Updater
    class EventStore
      def append(run_id:, event_type:, payload:); end
      def events(run_id:); end
      def mark_processed(run_id:, base_commit_sha:); end
      def processed?(run_id:); end
    end
  end
end
```

Implementations:

- `PostgresEventStore` for service mode using ActiveRecord models (`UpdaterEvent`, maybe `UpdaterRunToken`).
- `SqliteEventStore` for standalone mode using a local SQLite file and a minimal schema.

The result processor consumes the interface, not the storage backend.

### 5. Standalone SQLite is an event spool, not full app persistence

Do **not** convert the whole standalone Rails environment from `nulldb` to a normal persistent DB in the first iteration.
Instead:

- Add `sqlite3` dependency for standalone event capture.
- Create a tiny local schema with `runs`, `events`, and optional `logs` tables.
- Keep primary app standalone semantics unchanged: no UI, no webhook state, no persistent Project/MR/Run records.
- Delete SQLite file after successful run by default.
- Keep it when `DEPENDABOT_KEEP_UPDATER_EVENT_DB=true` or debug mode is enabled.

This avoids broad standalone regressions while solving the one thing upstream updater requires: durable-enough event
capture across HTTP requests during a single run.

## Internal API contract

Base path:

```text
/dependabot_internal
```

Auth:

```text
Authorization: <job token>
```

The token is scoped to exactly one run. Store only a digest in service mode. Use `ActiveSupport::SecurityUtils.secure_compare`
for comparisons.

Endpoints:

| Method  | Path                                               | Behavior                                                                           |
| ------- | -------------------------------------------------- | ---------------------------------------------------------------------------------- |
| `GET`   | `/update_jobs/:id/job`                             | Return job payload JSON for updater bootstrap.                                     |
| `POST`  | `/update_jobs/:id/update_dependency_list`          | Append `update_dependency_list` event.                                             |
| `POST`  | `/update_jobs/:id/create_pull_request`             | Append `create_pull_request` event.                                                |
| `POST`  | `/update_jobs/:id/update_pull_request`             | Append `update_pull_request` event.                                                |
| `POST`  | `/update_jobs/:id/close_pull_request`              | Append `close_pull_request` event.                                                 |
| `POST`  | `/update_jobs/:id/record_update_job_error`         | Append `record_update_job_error` event.                                            |
| `POST`  | `/update_jobs/:id/record_update_job_unknown_error` | Append `record_update_job_unknown_error` event.                                    |
| `POST`  | `/update_jobs/:id/record_update_job_warning`       | Append `record_update_job_warning` event.                                          |
| `POST`  | `/update_jobs/:id/create_dependency_submission`    | No-op initially or append for future dependency graph support.                     |
| `POST`  | `/update_jobs/:id/record_ecosystem_versions`       | Append or no-op; not required for first MR flow.                                   |
| `POST`  | `/update_jobs/:id/record_ecosystem_meta`           | Append or no-op; not required for first MR flow.                                   |
| `POST`  | `/update_jobs/:id/record_cooldown_meta`            | Append or no-op; useful for debugging cooldown behavior.                           |
| `POST`  | `/update_jobs/:id/increment_metric`                | No-op or metrics bridge.                                                           |
| `PATCH` | `/update_jobs/:id/mark_as_processed`               | Append `mark_as_processed`, store base commit SHA, mark run event stream complete. |

Request bodies use upstream shape:

```json
{
  "data": {
    "base-commit-sha": "abc123"
  }
}
```

Store payload as the value under `data`, plus event type and sequence number.

## Job payload builder

Replace `Dependabot::JobJsonCreator` with an upstream-compatible builder. The builder should produce the job document used
by `DEPENDABOT_JOB_PATH`.

Example shape:

```json
{
  "job": {
    "command": "update",
    "package-manager": "bundler",
    "allowed-updates": [{ "update-type": "all" }],
    "ignore-conditions": [],
    "existing-pull-requests": [],
    "existing-group-pull-requests": [],
    "dependency-groups": [],
    "security-advisories": [],
    "security-updates-only": false,
    "source": {
      "provider": "gitlab",
      "repo": "group/project",
      "directory": "/",
      "branch": "main",
      "hostname": "gitlab.example.com",
      "api-endpoint": "https://gitlab.example.com/api/v4"
    },
    "credentials-metadata": [{ "type": "git_source", "host": "gitlab.example.com" }],
    "experiments": {
      "enable_beta_ecosystems": true
    },
    "requirements-update-strategy": "bump_versions",
    "cooldown": {
      "default-days": 3
    },
    "exclude-paths": ["vendor/"]
  }
}
```

Mapping notes:

- `config_entry[:package_manager]` maps directly to upstream `package-manager`.
- `config_entry[:package_ecosystem]` maps to image name through a separate upstream image mapping.
- `allow` rules must become upstream `allowed-updates` keys with hyphenated strings.
- `ignore` rules must become upstream `ignore-conditions` keys with `source: "dependabot-gitlab config"`.
- `groups` must become `dependency-groups` array entries with `name` and `rules`.
- Existing DB MRs must become `existing-pull-requests` / `existing-group-pull-requests` so upstream can avoid duplicates.
- Security advisories must come from persisted vulnerability DB in service mode and from fetched/local advisory data in standalone.
- `updater-options` should be deprecated. If any options are still needed, map them explicitly into `experiments` or a named
  upstream job field. Generic pass-through to internal updater classes should be removed with this breaking change.

## Container runner changes

### Official image mapping

Introduce a resolver that maps config ecosystem/package manager names to upstream image suffixes. Examples:

| Package manager  | Config ecosystem | Upstream image suffix |
| ---------------- | ---------------- | --------------------- |
| `bundler`        | `bundler`        | `bundler`             |
| `npm_and_yarn`   | `npm`            | `npm`                 |
| `go_modules`     | `gomod`          | `gomod`               |
| `hex`            | `mix`            | `mix`                 |
| `submodules`     | `gitsubmodule`   | `gitsubmodule`        |
| `docker_compose` | `docker-compose` | `docker-compose`      |
| `dotnet_sdk`     | `dotnet-sdk`     | `dotnet-sdk`          |
| `pre_commit`     | `pre-commit`     | `pre-commit`          |
| `rust_toolchain` | `rust-toolchain` | `rust-toolchain`      |

Default pattern:

```text
ghcr.io/dependabot/dependabot-updater-%<upstream_image_ecosystem>s:%<dependabot_version>s
```

The app's `dependabot-omnibus` gem version and updater image tag should be locked together. Version mismatch is the main
compatibility risk because Rails result parsing and static PR message handling depend on the same payload shapes.

### Updater bootstrap command

Official updater images cannot run Rails rake tasks. The command should only prepare the environment and invoke upstream
scripts:

```sh
set -euo pipefail

if [ -n "${PROXY_CA_CERT_PATH:-}" ]; then
  cp "$PROXY_CA_CERT_PATH" /usr/local/share/ca-certificates/dependabot-proxy.crt
  update-ca-certificates
fi

curl --fail --silent --show-error \
  -H "Authorization: ${DEPENDABOT_JOB_TOKEN}" \
  "${DEPENDABOT_API_URL}/update_jobs/${DEPENDABOT_JOB_ID}/job" \
  -o /tmp/dependabot-job.json

export DEPENDABOT_JOB_PATH=/tmp/dependabot-job.json
export DEPENDABOT_REPO_CONTENTS_PATH=/home/dependabot/dependabot-updater/repo

bin/run fetch_files
bin/run update_files
```

If root is needed for `update-ca-certificates`, the runner should perform cert installation as root first and then execute
updater commands as user `dependabot`, matching the CLI's split between root cert update and dependabot command execution.

### Compose

- Keep worker Docker client/compose orchestration initially.
- Replace `x-updater` Rails environment with upstream updater env variables.
- Always add proxy service.
- Remove secret env vars from updater service entirely.
- Expose internal API URL from web/core service to updater container.
- Keep proxy log collection.

### Kubernetes

- Keep current pod-template based runner initially.
- Pod contains updater + proxy sidecar.
- Updater env points `DEPENDABOT_API_URL` at the web service internal DNS name.
- NetworkPolicy should allow updater pod to reach web service and DNS only; all internet access goes through proxy.
- Mount or inject proxy CA in a way official updater can install/trust.
- Longer term, pod templates can be simplified because Rails env no longer needs to be mounted into updater containers.

## Result processing

`Dependabot::Updater::ResultProcessor` processes captured events after the updater container exits.

Responsibilities by event:

| Event                             | Action                                                                                                                |
| --------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| `update_dependency_list`          | Persist dependency file list for the update job in service mode. In standalone, keep in local context only.           |
| `create_pull_request`             | Enforce open MR limits, convert payload to Dependabot objects, create branch/commit/MR, labels, approvals, automerge. |
| `update_pull_request`             | Find existing MR and update files/title/body through `Dependabot::PullRequestUpdater`.                                |
| `close_pull_request`              | Close matching MR, remove branch, comment reason, update DB state in service mode.                                    |
| `record_update_job_error`         | Persist `Update::Failure` in service mode; collect failure for standalone exit status.                                |
| `record_update_job_unknown_error` | Same as error plus richer details if available.                                                                       |
| `record_update_job_warning`       | Persist warning/log entry; does not necessarily fail run.                                                             |
| `mark_as_processed`               | Mark event stream complete and store base commit SHA.                                                                 |

Use upstream-generated PR text:

- `create_pull_request` and `update_pull_request` payloads already include `commit-message`, `pr-title`, and `pr-body`.
- Build `Dependabot::PullRequestCreator::Message.new(commit_message:, pr_name:, pr_message:)` and pass it into the GitLab
  creator path instead of rebuilding the message in Rails.
- Keep app-specific message footer injection for GitLab commands in service mode by appending to `pr-body` during result
  processing, not inside updater.

Object conversion:

- Convert payload dependencies to `Dependabot::Dependency` with `previous_version`, `previous_requirements`, `requirements`,
  `removed`, and `directory`.
- Convert payload updated files to `Dependabot::DependencyFile`. Respect `operation`, `deleted`, `support_file`,
  `content_encoding`, `mode`, `type`, and `symlink_target`.
- Convert `dependency-group` payload to a `Dependabot::DependencyGroup` or a small adapter where only metadata is needed.

Run status:

- If updater exits non-zero before `mark_as_processed`, mark run failed even if some events were captured.
- If error events exist, mark run failed unless they are known update-impossible cases that map to warning.
- If only impossible-update events exist, mark warning as current service-mode behavior does.
- If no errors and `mark_as_processed` exists, mark success.

## Standalone-specific design

Standalone currently uses `nulldb` (`config/database.yml`) and custom in-process Rails updater logic. Official updater images
break that assumption because the updater is no longer a Rails app.

### Local API server

Add a standalone internal API server object:

```ruby
Dependabot::Updater::StandaloneApiServer.start(
  run_id: run_uuid,
  token: token,
  job_payload: payload,
  event_store: sqlite_event_store
)
```

It should:

- bind to `127.0.0.1` by default;
- bind to a Docker-reachable address when the updater container must call it (`host.docker.internal` for Docker Desktop,
  gateway IP or host network for Linux/DinD);
- serve the same internal API contract as service mode;
- shut down after updater completion or timeout.

### SQLite event store

Add a local SQLite event store under:

```text
#{AppConfig.standalone_cache_path}/updater-events/<run_uuid>.sqlite3
```

Minimal schema:

```sql
CREATE TABLE runs (
  id TEXT PRIMARY KEY,
  processed INTEGER NOT NULL DEFAULT 0,
  base_commit_sha TEXT,
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  run_id TEXT NOT NULL,
  event_type TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE INDEX index_events_on_run_id_and_id ON events (run_id, id);
```

Retention:

- delete after successful run by default;
- keep on failure for diagnostics;
- always keep if debug flag is enabled.

Why SQLite and not in-memory only:

- Updater event payloads can contain large dependency file contents.
- SQLite avoids keeping all file contents in process memory.
- Local DB survives short-lived API-server thread restarts within the same run.
- It gives deterministic ordering without relying on shared Ruby objects.

Why not convert all standalone ActiveRecord to SQLite immediately:

- That would change many standalone semantics and tests at once.
- Standalone is documented as stateless and intentionally lacks advanced persisted features.
- The first migration only needs event capture; full standalone SQLite persistence can be a later, separate feature if wanted.

## Security model

- Updater containers never receive raw credentials.
- Proxy holds Git source and registry credentials.
- Updater receives only `credentials-metadata` in job payload.
- Internal API token is single-run scoped, short-lived, and not a GitLab/registry credential.
- Service-mode internal API should be network-restricted to updater workloads and workers where possible.
- Standalone local API binds only for the duration of one run.
- Direct credential env vars are removed from updater templates and compose config.
- Logs and sanitized pod/compose config must filter:
  - `DEPENDABOT_JOB_TOKEN`
  - proxy config
  - proxy CA when encrypted
  - any legacy `SETTINGS__*_TOKEN` variables during migration

## Configuration changes

### New settings

| Setting                                    | Description                                                                                                 | Default                                                                          |
| ------------------------------------------ | ----------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- |
| `SETTINGS__UPDATER_EXECUTION_MODE`         | `legacy_rake` or `upstream_api` during transition. Removed or fixed to `upstream_api` in the major release. | `legacy_rake` before major, `upstream_api` in major                              |
| `SETTINGS__UPDATER_INTERNAL_API_URL`       | Service-mode URL reachable by updater pods/containers.                                                      | derived from `DEPENDABOT_URL` or service DNS                                     |
| `SETTINGS__UPSTREAM_UPDATER_IMAGE_PATTERN` | Official updater image pattern.                                                                             | `ghcr.io/dependabot/dependabot-updater-%<upstream_image_ecosystem>s:%<version>s` |
| `SETTINGS__STANDALONE_EVENT_DB_PATH`       | Optional base path for standalone SQLite event DB files.                                                    | `AppConfig.standalone_cache_path/updater-events`                                 |
| `SETTINGS__KEEP_UPDATER_EVENT_DB`          | Keep standalone SQLite event DB after success.                                                              | `false`                                                                          |

### Removed or deprecated settings

| Setting                                 | Change                                                                       |
| --------------------------------------- | ---------------------------------------------------------------------------- |
| `SETTINGS__CREDENTIAL_PROXY_ENABLED`    | Removed/ignored. Proxy is mandatory.                                         |
| `SETTINGS__UPDATER_TEMPLATE_PATH`       | Kept during transition, simplified after templates no longer run Rails.      |
| `SETTINGS__DELETE_UPDATER_CONTAINER`    | Kept if debug workflows still need it.                                       |
| `SETTINGS__COMPOSE_UPDATER_ALWAYS_PULL` | Kept or folded into image pull policy.                                       |
| `updater-options` config key            | Deprecated/removed unless specific fields are mapped to upstream job fields. |

## Deployment impact

### Service mode Docker Compose

- Worker still needs Docker access initially.
- Updater images switch from `andrcuns/dependabot-gitlab-*` to official upstream images.
- The proxy service is always created for updater runs.
- Updater service no longer contains Rails env, DB env, or application secrets.
- Web service must be reachable from updater containers on the internal API URL.

### Service mode Kubernetes

- Updater pods use official upstream updater images.
- Proxy sidecar remains mandatory.
- Web service exposes internal API route within cluster.
- NetworkPolicy should allow:
  - updater -> web internal API;
  - updater/proxy -> DNS;
  - proxy -> external GitLab/registries;
  - block direct updater egress to external internet.
- RBAC can stay similar initially because worker still creates pods from templates.

### Standalone image

- Standalone image no longer needs Rails code inside ecosystem updater images.
- Standalone runner image still needs enough Rails app code to parse config, build job payloads, start local API, and process results.
- Official updater image runs as a separate container.
- Add SQLite runtime dependency to standalone runner image.

## Migration phases

### Phase 1: Event contract and storage

- Add upstream event fixtures from official CLI/updater runs.
- Add `UpdaterEvent` and token persistence for service mode.
- Add `SqliteEventStore` for standalone.
- Add event store interface and shared event parser.
- Add internal API controller/server code with auth.

### Phase 2: Job payload builder

- Replace `JobJsonCreator` with upstream-compatible payload builder.
- Add mappers for rules, groups, existing MRs, advisories, credentials metadata, cooldown, source fields.
- Add golden payload specs.

### Phase 3: Container runner upstream mode

- Add official image resolver.
- Add proxy-only validation.
- Change Compose runner in `upstream_api` mode to run official image bootstrap command.
- Change K8s runner in `upstream_api` mode to run official image bootstrap command.
- Ensure proxy CA install works with official images.

### Phase 4: Result processor

- Add object conversion from updater payloads.
- Refactor GitLab MR creator to accept static upstream message payloads.
- Implement create/update/close/error/processed event handling.
- Preserve service-mode DB associations and standalone no-persistence behavior.

### Phase 5: Standalone flow

- Add standalone local API server.
- Add SQLite event DB lifecycle.
- Update standalone rake tasks to use official updater image path.
- Keep old standalone rake behavior only behind transition flag until major release.

### Phase 6: Breaking cleanup

- Remove direct credential injection path.
- Remove custom Rails ecosystem updater image build path.
- Remove obsolete dependabot-core wrappers:
  - `Dependabot::Files::Fetcher`
  - `Dependabot::Files::Parser`
  - `Dependabot::Update::Checker`
  - `Dependabot::Files::Updater`
  - `Dependabot::JobJsonCreator`
  - `Dependabot::MultiDirFileFetcher`
  - `Dependabot::UpdatedDependency` if no longer needed after result conversion refactor
- Remove updater Rails rake task execution from service-mode runners.
- Update docs and release notes for breaking major release.

## Testing strategy

### Unit tests

- Job payload builder golden fixtures for common ecosystems.
- Rule/group/advisory/existing-MR mappers.
- Internal API auth and event persistence.
- Event parser and payload-to-Dependabot object conversion.
- Result processor per event type.
- SQLite event store ordering, retention, cleanup, and large payload handling.

### Service-mode integration tests

- Stub official updater event sequence and verify GitLab MR operations.
- Compose runner command/env generation with mandatory proxy.
- Kubernetes pod spec generation with mandatory proxy and internal API URL.
- Failure when proxy config cannot be built.

### Standalone tests

- Local API server receives updater-like events and writes SQLite.
- Standalone result processor creates/updates MRs without app DB persistence.
- SQLite DB is removed on success and retained on failure/debug.
- Existing standalone limitations remain documented: no UI, no webhook commands, no persistent run history.

### Optional end-to-end tests

- Run official `ghcr.io/dependabot/dependabot-updater-bundler` image against a fixture GitLab project.
- Verify proxy-only credential injection by asserting updater env does not contain GitLab/registry secrets.
- Verify private registry access through proxy.

## Risks and mitigations

| Risk                                               | Impact                                 | Mitigation                                                                         |
| -------------------------------------------------- | -------------------------------------- | ---------------------------------------------------------------------------------- |
| Official updater image cannot trust proxy CA       | All registry/Git traffic fails         | Bootstrap CA installation before updater command; test in Compose and K8s.         |
| App gem version and updater image version drift    | Payload shape or behavior mismatch     | Pin updater image tag to dependabot-core gem version; document lockstep upgrade.   |
| Internal API is reachable too broadly              | Token abuse within network             | Single-run scoped tokens, network policies, short token TTL, no reusable secrets.  |
| Event payloads are large                           | Memory pressure                        | Persist event payloads immediately; use SQLite spool in standalone.                |
| Standalone loses stateless property                | User workflow regression               | SQLite is per-run local spool only; cleanup by default; no full persistent app DB. |
| Result processor diverges from current MR behavior | Labels/reviewers/automerge regressions | Reuse/refactor existing GitLab MR creator; add fixture-based processor tests.      |
| Updater emits new endpoint types                   | API returns 501 and fails run          | Implement known noisy endpoints as no-op appenders; log unknown endpoint clearly.  |
| Proxy-only is breaking                             | Users with disabled proxy must migrate | Major release notes; migration guide; clear startup validation.                    |

## Open questions

1. Should service mode store all internal API events forever with run logs, or prune them with `expire_run_data`?
2. Should standalone keep SQLite DB on failure by default, or only when debug is enabled?
3. Should `updater-options` be removed outright, or kept as an explicit `experiments` map with a new name?
4. Should the internal API be implemented as Rails controllers or a mounted Rack endpoint that can also run inside the standalone local server?

## Recommended first implementation slice

Build the smallest vertical slice for one ecosystem (`bundler`) in service mode:

1. Add event store and internal API endpoints.
2. Add upstream job payload builder for normal version updates.
3. Run official bundler updater image with mandatory proxy.
4. Capture `update_dependency_list`, `create_pull_request`, `mark_as_processed`.
5. Process one `create_pull_request` event into a GitLab MR using static upstream PR message.
6. Add standalone SQLite/local API support after service-mode event processor is proven.

This validates the architecture before migrating single-dependency, recreate, grouped updates, and full standalone flows.
