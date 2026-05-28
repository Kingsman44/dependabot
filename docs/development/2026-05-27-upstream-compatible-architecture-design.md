# Upstream-Compatible Architecture Design

**Status:** Draft
**Date:** 2026-05-27
**Scope:** Broad refactor of dependency-update execution to align with upstream `dependabot-core` updater architecture

## Goal

Refactor the application so its execution model matches the entrypoint and HTTP-callback protocol of upstream `dependabot-core` updater images. This enables:

- Reuse of upstream image entrypoints (`bin/run update_files`) without re-implementing update logic in this app.
- Restored support for ecosystems that ship custom entrypoints, specifically **nuget**, whose `bin/run` is a PowerShell script (`main.ps1`) that reimplements the entire update process and cannot be invoked via this app's current rake-task wrapper.
- A single execution model (container-based) across all deployment modes.
- Smaller surface area in this repository, since update logic, file fetching, dependency parsing, and checker selection all live upstream.

## Non-goals

- Implementing upstream `update_graph` command (Dependency Submission API). Deferred to a separate spec.
- Changing the public `/api/v2` external API surface, Vue frontend, or webhook processing.
- Replacing GitLab integration code (branch/MR/label/issue helpers). These are reused with new adapters.
- Migrating to upstream image build pipelines. This repository continues to publish its own ecosystem images on top of upstream's bases.

## Background

### Current architecture

Dependency updates currently execute in-process inside a Rails worker (GoodJob) using the `dependabot-omnibus` gem. The `Dependabot::Update::Runner` service object orchestrates the full update lifecycle:

1. `Dependabot::Files::Fetcher` clones the project and fetches manifest files.
2. `Dependabot::Files::Parser` parses dependencies.
3. `Dependabot::Update::RuleHandler` filters dependencies by allow/ignore configuration.
4. `Dependabot::Update::Checker` determines the new version per dependency via `Dependabot::UpdateCheckers`.
5. `Dependabot::MergeRequest::CreateService` creates a GitLab branch + MR for each update.
6. `Dependabot::Update::Operations::*` runs vulnerability-issue and obsolete-MR cleanup.

Three deployment modes exist:

- **Integrated** (default): updates run in the same Rails app component that serves the API. Single process.
- **Service mode**: web/worker components are separate; worker shells out to a per-ecosystem container via `Container::Orchestrator`. Container runs `bundle exec rake dependabot:update[...]`, which re-enters the same Ruby update path inside the container.
- **Standalone**: no database. Updates triggered by `rake dependabot:update[...]`. Same in-process update path.

### Upstream architecture

Upstream's `dependabot-core` updater (`tmp/dependabot-core/updater/`) defines a single, well-known entrypoint:

```
bin/run [update_files|update_graph]
```

The script reads `DEPENDABOT_JOB_PATH` (a JSON file conforming to `Dependabot::Job::PERMITTED_KEYS`) and posts results to `DEPENDABOT_API_URL` using `DEPENDABOT_JOB_TOKEN` for auth. Endpoints used:

- `POST /update_jobs/:id/create_pull_request`
- `POST /update_jobs/:id/update_pull_request`
- `POST /update_jobs/:id/close_pull_request`
- `POST /update_jobs/:id/record_update_job_error`
- `POST /update_jobs/:id/record_update_job_unknown_error`
- `POST /update_jobs/:id/record_update_job_warning`
- `POST /update_jobs/:id/record_ecosystem_versions`
- `POST /update_jobs/:id/record_ecosystem_meta`
- `POST /update_jobs/:id/record_cooldown_meta`
- `POST /update_jobs/:id/update_dependency_list`
- `POST /update_jobs/:id/increment_metric`
- `GET  /update_jobs/:id/blocked_versions`
- `PATCH /update_jobs/:id/mark_as_processed`

In upstream's hosted service, a central API receives these callbacks. The official `dependabot-cli` (`tmp/cli/internal/server/api.go`) implements the same contract via an in-process Go HTTP server bound to `127.0.0.1:0`, with results captured in memory.

### The nuget problem

Nuget's image (`tmp/dependabot-core/nuget/Dockerfile`) overrides `bin/run` with a PowerShell script:

```
COPY --chown=dependabot:dependabot nuget/updater/* $DEPENDABOT_HOME/dependabot-updater/bin/
RUN chmod +x $DEPENDABOT_HOME/dependabot-updater/bin/run
```

The PowerShell entrypoint reads `$env:DEPENDABOT_JOB_PATH` and posts callbacks the same way. It does not honor this app's `rake dependabot:update[...]` invocation. As long as this app drives updates via rake tasks, nuget cannot be supported.

## Decisions

All decisions captured during brainstorming, with rationale:

| Decision | Choice |
|---|---|
| Scope | Full replace. Remove in-process update path entirely. |
| Integrated mode | Dropped. All updates run via container. |
| Commands in scope | `update_files` only. `update_graph` deferred. |
| Internal API placement | New namespace `/api/internal`, separate auth. |
| MR pipeline | Rewrite to consume upstream entity shapes directly. |
| Scheduling | Keep current `Update::Job` AR-based scheduling; translate to `job.json` at run time. |
| Cleanup | Remove all dead code in the same refactor branch. |
| GitLab-only features | Run as post-callback hooks server-side. |
| Filtering (allow/ignore) | Encoded in `job.json` and enforced by upstream `Job#allowed_update?` inside the container. `RuleHandler` deleted. |
| Test deployment mode | `Container::Rake::Runner` execs the real upstream `bin/run` in-process against an in-process internal API. |
| Auth model | Per-run token persisted on `Update::Run` (encrypted), verified by middleware. |
| Persistence | Add warnings table, ecosystem versions/meta/cooldown JSONB columns to `Update::Run`. Metrics routed to Yabeda, not persisted. |
| Sequencing | Strangler-fig branch, atomic cutover. |
| `job.json` delivery | Built **inside** the container by a rake task (`dependabot:build_job_json`) shipped in the image. No env-var blob, no API-fetch endpoint. |
| Advisory caching | `Github::Vulnerabilities::LocalStore` backed by `Rails.cache` with 1h TTL. Full ecosystem advisory list embedded in `job.json`; container filters per-dependency via upstream `Job#security_advisories_for`. |
| Standalone mode | `RunStore` abstraction with `Persistent` (AR) and `InMemory` (struct + mutex) backends. Embedded `CallbackServer` (Puma on `127.0.0.1:0`) mirrors `dependabot-cli`. |


## Architecture overview

```
Scheduler / Webhook --> Update::Job (AR) --> UpdateRunnerJob (GoodJob)
                                                |
                                                v
   1. Create Update::Run row
   2. Mint per-run DEPENDABOT_JOB_TOKEN (persisted encrypted on Run)
   3. Container::Orchestrator.call(run, project, package_ecosystem, command)
                                                |
                                                v
   Container runtime (compose / k8s / rake-test)
     ENTRYPOINT: /usr/local/bin/dependabot-entrypoint
       1. cd /home/dependabot/app
       2. bundle exec rake dependabot:build_job_json
            -> Dependabot::Updater::JobJsonTask
                 -> Updater::JobJsonBuilder.call(context: ...)
                      -> BuilderContext (DB in service mode, env in standalone)
                      -> Github::Vulnerabilities::LocalStore (Rails.cache, 1h)
                 -> writes $DEPENDABOT_JOB_PATH
       3. cd /home/dependabot/dependabot-updater
       4. exec bin/run "$@"   (CMD: update_files)
                                                |
                                  HTTP callbacks |  Bearer DEPENDABOT_JOB_TOKEN
                                                v
   /api/internal/update_jobs/:job_id/*
     middleware: lookup Run via RunStore, verify token
     handlers: Updater::Callbacks::* (one per upstream endpoint)
       - create_pull_request  -> Gitlab::Mr::CreateFromChange
       - update_pull_request  -> Gitlab::Mr::UpdateFromChange
       - close_pull_request   -> Gitlab::Mr::Close
       - record_update_job_error    -> RunStore#record_failure
       - record_update_job_warning  -> RunStore#record_warning
       - record_ecosystem_versions  -> RunStore#record_ecosystem_versions
       - record_ecosystem_meta      -> RunStore#record_ecosystem_meta
       - record_cooldown_meta       -> RunStore#record_cooldown_meta
       - update_dependency_list     -> RunStore#record_dependency_list
       - increment_metric           -> Yabeda
       - mark_as_processed          -> Run finalize, enqueue PostUpdateHooksJob
                                                |
                                                v
   PostUpdateHooksJob (service mode) / inline (standalone)
     - VulnerabilityIssueCreation
     - ObsoleteVulnerabilityIssueCleanup
     - ObsoleteMrCleanup
```

### Standalone mode delta

```
$ rake dependabot:update[project,ecosystem,dir]
    |
    v
Updater::CallbackServer (Puma on 127.0.0.1:<ephemeral port>)
    | binds Internal::Api root
    | backed by Updater::RunStore::InMemory
    v
Container::Orchestrator
    | DEPENDABOT_API_URL=http://host.docker.internal:<port>
    | BUILDER_PROJECT_NAME, BUILDER_PACKAGE_ECOSYSTEM, ... (in env)
    v
[ updater container, identical to service mode ]
    |  callbacks
    v
CallbackServer (in-memory accumulation)
    |
    v
On container exit: server shutdown, exit(failures.empty? ? 0 : 1)
```

This pattern mirrors `dependabot-cli` (`tmp/cli/internal/server/api.go:43-66`, `tmp/cli/internal/infra/run.go:150`), which solves the same stateless problem the same way.


## Components

### New components

| Component | Type | Path | Purpose |
|---|---|---|---|
| `Updater::JobJsonBuilder` | ApplicationService | `app/services/updater/job_json_builder.rb` | Builds upstream-shaped `job.json` Hash from project/configuration/run context. |
| `Updater::JobTokenIssuer` | ApplicationService | `app/services/updater/job_token_issuer.rb` | Generates token, persists via `RunStore`. |
| `Updater::RunStore` | Module | `app/services/updater/run_store.rb` | Storage abstraction. `RunStore.current` returns configured backend. |
| `Updater::RunStore::Persistent` | Class | `app/services/updater/run_store/persistent.rb` | AR-backed. Service mode. |
| `Updater::RunStore::InMemory` | Class | `app/services/updater/run_store/in_memory.rb` | Mutex-guarded Hash. Standalone mode. |
| `Updater::CallbackServer` | Class | `app/services/updater/callback_server.rb` | Embedded Puma server. Mounts `Internal::Api` on `127.0.0.1:0`. |
| `Internal::Api` | Grape API | `app/api/internal/api.rb` | Root of internal API. |
| `Internal::UpdateJobs` | Grape API | `app/api/internal/update_jobs.rb` | Callback endpoints. |
| `Internal::Concerns::JobTokenAuth` | Grape concern | `app/api/internal/concerns/job_token_auth.rb` | Bearer-token middleware. |
| `Updater::Callbacks::CreatePullRequest` | ApplicationService | `app/services/updater/callbacks/create_pull_request.rb` | Translates upstream payload to `Gitlab::Mr::CreateFromChange`. |
| `Updater::Callbacks::UpdatePullRequest` | ApplicationService | `app/services/updater/callbacks/update_pull_request.rb` | |
| `Updater::Callbacks::ClosePullRequest` | ApplicationService | `app/services/updater/callbacks/close_pull_request.rb` | |
| `Updater::Callbacks::RecordError` | ApplicationService | `app/services/updater/callbacks/record_error.rb` | |
| `Updater::Callbacks::RecordWarning` | ApplicationService | `app/services/updater/callbacks/record_warning.rb` | |
| `Updater::Callbacks::RecordEcosystemVersions` | ApplicationService | `app/services/updater/callbacks/record_ecosystem_versions.rb` | |
| `Updater::Callbacks::RecordEcosystemMeta` | ApplicationService | `app/services/updater/callbacks/record_ecosystem_meta.rb` | |
| `Updater::Callbacks::RecordCooldownMeta` | ApplicationService | `app/services/updater/callbacks/record_cooldown_meta.rb` | |
| `Updater::Callbacks::UpdateDependencyList` | ApplicationService | `app/services/updater/callbacks/update_dependency_list.rb` | Persists dependency_files to `Update::Job#dependency_files`. |
| `Updater::Callbacks::IncrementMetric` | ApplicationService | `app/services/updater/callbacks/increment_metric.rb` | Routes to Yabeda. |
| `Updater::Callbacks::MarkAsProcessed` | ApplicationService | `app/services/updater/callbacks/mark_as_processed.rb` | Finalizes run, enqueues PostUpdateHooksJob. |
| `Gitlab::Mr::CreateFromChange` | ApplicationService | `app/services/gitlab/mr/create_from_change.rb` | Consumes upstream `create_pull_request` payload, creates GitLab MR. |
| `Gitlab::Mr::UpdateFromChange` | ApplicationService | `app/services/gitlab/mr/update_from_change.rb` | |
| `Gitlab::Mr::Close` | ApplicationService | `app/services/gitlab/mr/close.rb` | |
| `PostUpdateHooksJob` | GoodJob | `app/jobs/post_update_hooks_job.rb` | Runs the three GitLab-only post-hooks asynchronously. |
| `Dependabot::Updater::JobJsonTask` | Task object | `lib/dependabot/updater/job_json_task.rb` | Invoked by rake task inside container. |
| `Dependabot::Updater::BuilderContext` | Factory | `lib/dependabot/updater/builder_context.rb` | Resolves run context from DB (service) or env (standalone). |
| `Dependabot::Updater::BuilderContext::ServiceContext` | Class | `lib/dependabot/updater/builder_context/service_context.rb` | DB lookup. |
| `Dependabot::Updater::BuilderContext::StandaloneContext` | Class | `lib/dependabot/updater/builder_context/standalone_context.rb` | Env-var driven. |
| `Dependabot::Updater::ApiClient` | HTTP client | `lib/dependabot/updater/api_client.rb` | Used by `JobJsonTask` to POST early-failure errors. |
| `dependabot:build_job_json` | Rake task | `lib/tasks/dependabot.rake` | Container-side entrypoint into `JobJsonTask`. |
| `dependabot-entrypoint` | Bash script | `containers/dependabot-entrypoint` | Image ENTRYPOINT. Runs rake task, then execs `bin/run`. |
| `Update::Warning` | AR model | `app/models/update/warning.rb` | Mirrors `Update::Failure` shape. |

### Modified components

| Component | Change |
|---|---|
| `UpdateRunnerJob`, `VulnerabilityUpdateJob` | Rewritten to create Run via RunStore, mint token, call Container::Orchestrator. No more in-process update logic. |
| `Container::Orchestrator` | New signature `(run:, project:, package_ecosystem:, command: "update_files")`. Builds env hash for the wrapper. |
| `Container::RunnerBase` | Drops `rake_task` helper. Adds `command`/`env_vars` accessors. |
| `Container::Compose::Runner` | Container `command:` becomes `["update_files"]`. Env includes the DEPENDABOT_* group. Sanitization extended for `DEPENDABOT_JOB_TOKEN`. |
| `Container::Kubernetes::Runner` | Pod template `args:` becomes `["update_files"]`. Same env additions. Same sanitization additions. |
| `Container::Rake::Runner` (test mode) | Execs upstream `bin/run update_files` from `tmp/dependabot-core/updater/bin/` in a subprocess with the same env vars. Internal API runs as in-process Puma instance. |
| `Update::Run` | New columns: `job_token` (encrypted), `base_commit_sha`, `ecosystem_versions` (jsonb), `ecosystem_meta` (jsonb), `cooldown_meta` (jsonb). New status: `system_failure`. has_many :warnings. |
| `Update::Job` | `dependency_files` column kept; now populated by `Updater::Callbacks::UpdateDependencyList`. |
| `Github::Vulnerabilities::LocalStore` | Inner `RequestStore` preserved; outer wrap via `Rails.cache.fetch(key, expires_in: 1.hour)` so cache survives across runs and across updater containers. |
| `docker-compose.yml` | `x-updater` adds `DEPENDABOT_JOB_PATH` default; per-run env injected dynamically. |
| `kube/updater-pod-template.yaml` (reference) | Drops rake command; adds `args: [update_files]` and DEPENDABOT_* env. |
| `Dockerfile.ecosystem` | Adds `COPY containers/dependabot-entrypoint`, replaces ENTRYPOINT. |
| `lib/tasks/dependabot.rake` | Standalone `dependabot:update` rewritten to boot CallbackServer, call Orchestrator. The `if AppConfig.app_component == "updater"` branches are deleted. New `dependabot:build_job_json` task added. |

### Deleted components

| Component | Reason |
|---|---|
| `Dependabot::Update::Base` | Replaced by container-driven flow. |
| `Dependabot::Update::Runner` | Same. |
| `Dependabot::Update::Checker` | Upstream `UpdateChecker` runs in container. |
| `Dependabot::Update::RuleHandler` | Filtering owned by upstream `Job#allowed_update?` via `job.json`. |
| `Dependabot::Update::ServiceMode::Runner`, `ServiceMode::Checker` | No more service-mode split. |
| `Dependabot::Update::Operations::ServiceMode::*` | Same. |
| `Dependabot::Files::Fetcher`, `Files::Parser`, `Files::Updater` | Upstream code runs in container. |
| `Dependabot::JobJsonCreator` | Replaced by `Updater::JobJsonBuilder` (full schema). |
| `Dependabot::MergeRequest::CreateService` | Replaced by `Gitlab::Mr::CreateFromChange`. |
| `Dependabot::MergeRequest::RecreateService` | Subsumed by `Gitlab::Mr::UpdateFromChange`. |
| `Dependabot::MergeRequest::ServiceMode::CreateService` | No more split. |
| `Job::Triggers::DependencyUpdate`, `SingleDependencyUpdate`, `MergeRequestRecreate`, `ServiceMode::*` | Replaced by direct `UpdateRunnerJob` enqueue. |
| `AppConfig#integrated?` + 6 call sites | Mode dropped. |
| In-container `dependabot:update`, `dependabot:update_single_dependency` rake task branches | Replaced by upstream `bin/run`. |

### Untouched

- `Configuration` model + `.dependabot.yml` parsing.
- `Project`, `MergeRequest` AR models.
- Webhook processing.
- Vue frontend; `/api/v2` external API surface.
- `Github::Vulnerabilities::Fetcher` (only the cache layer in `LocalStore` changes).
- Credential proxy (`Dependabot::Proxy::*`).
- CI build pipelines beyond baking in the wrapper.


## Data flow (single update, service mode)

Tracing a scheduled regular version update for an npm project.

**Step 0.** `DynamicJobScheduler` observes `Update::Job` with `next_run_at <= now`. Enqueues `UpdateRunnerJob.perform_later(update_job.id)`.

**Step 1.** `UpdateRunnerJob#perform`:

```ruby
update_job = Update::Job.find(update_job_id)
run_store  = Updater::RunStore::Persistent.new
run = run_store.create_run!(update_job: update_job)
# run.id is DEPENDABOT_JOB_ID, run.job_token is DEPENDABOT_JOB_TOKEN

Container::Orchestrator.call(
  run: run,
  project: update_job.project,
  package_ecosystem: update_job.package_ecosystem,
  command: "update_files"
)
```

`Update::Run` now exists with `status: :running`, encrypted token, `started_at`.

**Step 2.** `Container::Orchestrator` builds the env hash:

```
DEPENDABOT_JOB_ID    = run.id
DEPENDABOT_JOB_TOKEN = run.job_token (decrypted)
DEPENDABOT_API_URL   = AppConfig.internal_api_url
DEPENDABOT_JOB_PATH  = /tmp/dependabot/job.json
```

In standalone mode, additionally `BUILDER_PROJECT_NAME`, `BUILDER_PACKAGE_ECOSYSTEM`, `BUILDER_DIRECTORY`, `BUILDER_CONFIG_NAME`.

`Compose::Runner.call` (or `Kubernetes::Runner.call`) launches the container with `command: ["update_files"]`. Orchestrator blocks on container completion.

**Step 3.** Wrapper script runs inside container:

```bash
cd /home/dependabot/app
bundle exec rake dependabot:build_job_json
cd /home/dependabot/dependabot-updater
exec bin/run update_files
```

`Dependabot::Updater::JobJsonTask` executes:

1. `BuilderContext.from_env` returns `ServiceContext.new(job_id: ENV["DEPENDABOT_JOB_ID"])`.
2. `ServiceContext` opens DB connection, finds `Update::Run`, walks to `update_job.project.configuration` and `update_job.config_entry`.
3. `JobJsonBuilder.call(context:)` maps configuration to upstream `PERMITTED_KEYS` schema (allow -> allowed_updates, ignore -> ignore_conditions, groups -> dependency_groups, registries -> credentials, etc.).
4. Writes JSON to `$DEPENDABOT_JOB_PATH`.

**Step 4.** Upstream `bin/run update_files`:

- Reads `$DEPENDABOT_JOB_PATH`, builds `Dependabot::Job`.
- `FileFetcherCommand#run` clones repo, captures `base_commit_sha`, fetches files.
- Posts `record_ecosystem_versions` callback.
- `UpdateFilesCommand` builds `DependencySnapshot`, fires `update_dependency_list` and `record_ecosystem_meta`.
- For each allowed dependency: runs checker, builds `DependencyChange`, fires `create_pull_request`.
- On errors/warnings: fires `record_update_job_error` / `record_update_job_warning`.
- Finally: fires `mark_as_processed` with `base_commit_sha`.

**Step 5.** Each callback hits `/api/internal/update_jobs/:job_id/<endpoint>`:

- `JobTokenAuth` middleware: `RunStore.find(job_id)` -> verify Bearer token via `secure_compare` -> stash run in request context.
- `Updater::Callbacks::*` service translates payload and applies persistence/GitLab actions.

**Step 6.** `Updater::Callbacks::MarkAsProcessed`:

1. Persists `base_commit_sha` to `Update::Run`.
2. Computes final status: `success` if zero failures, `failed` otherwise.
3. Sets `run.status`, `run.finished_at`.
4. Enqueues `PostUpdateHooksJob.perform_later(run.id)`.
5. Clears `run.job_token` (future callbacks return 401).

**Step 7.** `Container::Orchestrator` observes container exit, runs teardown. `UpdateRunnerJob` returns. If container exited without sending `mark_as_processed`, outer rescue calls `run_store.fail_run!(run, error:)` and sets status to `system_failure`.

**Step 8.** `PostUpdateHooksJob#perform(run_id)` runs:

1. `VulnerabilityIssueCreation.call(run)`
2. `ObsoleteVulnerabilityIssueCleanup.call(run)`
3. `ObsoleteMrCleanup.call(run)`

Each is independent; failures don't block siblings. Standalone mode skips per existing `AppConfig.standalone?` guards.

### Variant: security update

`JobJsonBuilder` populates `security_advisories` via `Github::Vulnerabilities::LocalStore` (now cached in `Rails.cache`, 1h TTL). Sets `security_updates_only: true`. Operation class inside container becomes `Operations::CreateSecurityUpdatePullRequest`.

### Variant: force-recreate

`UpdateRunnerJob.perform_later(update_job_id, recreate_for: dep_name)`. `JobJsonBuilder` sets `updating_a_pull_request: true`, `dependencies: [dep_name]`, populates `existing_pull_requests` from `MergeRequest` AR rows. Operation class becomes `Operations::RefreshVersionUpdatePullRequest`.

### Variant: standalone mode

Same as above except:

- Entrypoint is `rake dependabot:update[...]` instead of GoodJob.
- Orchestrator boots `Updater::CallbackServer` on `127.0.0.1:0` before spawning container.
- `DEPENDABOT_API_URL` points at the embedded server.
- `BUILDER_*` env vars are passed to the container so its `JobJsonTask` can resolve context without DB access.
- `RunStore::InMemory` accumulates callbacks.
- Post-hooks run inline.
- Process exit code is 0 if run finalized as success, 1 otherwise.

### Callback ordering invariants

| Callback | Order |
|---|---|
| `record_ecosystem_versions` | Once, after file fetch |
| `update_dependency_list` | Once, before update loop |
| `record_ecosystem_meta`, `record_cooldown_meta` | Around update loop start |
| `create/update/close_pull_request` | Zero or more during loop, any order |
| `record_update_job_error/warning` | Zero or more, any time |
| `increment_metric` | Zero or more, any time |
| `mark_as_processed` | Always last, exactly once |

Handlers are idempotent or row-appending; only `mark_as_processed` finalizes state, and second invocations no-op.


## Data model and persistence

### Schema changes

```
update_runs:
  + job_token             :string  (encrypted via Rails AR encryption)
  + base_commit_sha       :string
  + ecosystem_versions    :jsonb   default: {}
  + ecosystem_meta        :jsonb   default: {}
  + cooldown_meta         :jsonb   default: {}

update_warnings (NEW):
  id                      :bigint
  update_run_id           :bigint  fk -> update_runs, indexed
  warn_type               :string  null: false
  warn_title              :string  null: false
  warn_description        :text    null: false
  created_at, updated_at  :datetime
```

No index on the JSONB columns; they are display-only.

### Model changes

**`Update::Run`:**

```ruby
class Update::Run < ApplicationRecord
  encrypts :job_token, deterministic: false

  has_many :warnings, class_name: "Update::Warning",
           foreign_key: :update_run_id, dependent: :destroy

  enum :status, { running: 0, success: 1, failed: 2, system_failure: 3 }
end
```

`system_failure` is distinct from `failed`: it represents container abnormal exit (orchestrator-detected) rather than upstream-reported update problems.

**`Update::Warning`:** mirrors `Update::Failure`, belongs_to `:run`.

### RunStore interface

Duck-typed module; both backends implement:

```
create_run!(update_job:, started_at:)         -> run
find(job_id)                                  -> run or nil
verify_token(run, candidate_token)            -> boolean
fail_run!(run, error:)                        -> void  (sets system_failure)
finalize_run!(run, base_commit_sha:, status:) -> void
record_failure(run, error_type:, error_details:)
record_warning(run, warn_type:, warn_title:, warn_description:)
record_ecosystem_versions(run, payload)
record_ecosystem_meta(run, payload)
record_cooldown_meta(run, payload)
record_dependency_list(run, dependencies:, dependency_files:)
record_pull_request(run, merge_request_record)
```

### Backends

**`RunStore::Persistent`** wraps AR. `verify_token` uses `ActiveSupport::SecurityUtils.secure_compare`. Token cleared on finalize.

**`RunStore::InMemory`** wraps a Hash + Mutex. Run is a Struct with the same accessor surface. `id` is a UUID string. Used only for the lifetime of one rake invocation.

Standalone mode containers do **not** consult `RunStore::InMemory` during `JobJsonTask` — they read project/config from `BUILDER_*` env vars and call `Dependabot::Config::Fetcher` directly. The in-memory store backs only the callback HTTP path.

### Lifecycle states

```
       create_run!
            v
        running
       / |    \
      v  v     v
 success failed system_failure
```

| From | To | Trigger |
|---|---|---|
| running | success | mark_as_processed, zero Update::Failure rows |
| running | failed | mark_as_processed, >=1 failure rows |
| running | system_failure | Orchestrator detects container exit without mark_as_processed |

All terminal transitions clear `job_token`.

### Failure / warning / system_failure

| Category | Source | Storage | Affects status |
|---|---|---|---|
| Update::Failure | `record_update_job_error` callbacks | row | yes -> failed |
| Update::Warning | `record_update_job_warning` callbacks | row | no |
| system_failure | Container abnormal exit | status + synthetic Update::Failure with error_type "container_crash" | yes -> system_failure |


## Internal API contract

### Mount

```ruby
# app/api/api.rb
mount V2::Api       => "/v2"
mount Internal::Api => "/internal"
```

In service mode, internal API serves under `/api/internal/*` on the main web server. In standalone mode, `Updater::CallbackServer` mounts `Internal::Api` at root on `127.0.0.1:<ephemeral>`.

### Authentication

`Internal::Concerns::JobTokenAuth` — Grape concern with a `before` filter:

```ruby
helpers do
  def run_store
    Updater::RunStore.current
  end

  def current_run
    @current_run ||= run_store.find(declared_params[:job_id]) || error!("Unknown job", 404)
  end

  def authenticate_job_token!
    token = parse_bearer_token(headers["Authorization"])
    error!("Unauthorized", 401) unless token
    error!("Unauthorized", 401) unless run_store.verify_token(current_run, token)
  end
end

before { authenticate_job_token! }
```

`Updater::RunStore.current` resolves the configured backend. Service mode: returns `RunStore::Persistent`. Standalone: returns the `RunStore::InMemory` instance injected by `CallbackServer` via Rack middleware.

Error responses:
- Missing/malformed Authorization header -> 401
- Job not found -> 404
- Token mismatch or run finalized -> 401

### Endpoints

Path prefix: `/api/internal/update_jobs/:job_id`

| Endpoint | Method | Handler | Response |
|---|---|---|---|
| `/create_pull_request` | POST | `Callbacks::CreatePullRequest` | 204 / 400 / 422 |
| `/update_pull_request` | POST | `Callbacks::UpdatePullRequest` | 204 / 400 |
| `/close_pull_request` | POST | `Callbacks::ClosePullRequest` | 204 / 400 |
| `/record_update_job_error` | POST | `Callbacks::RecordError` | 204 |
| `/record_update_job_unknown_error` | POST | `Callbacks::RecordError` (unknown=true) | 204 |
| `/record_update_job_warning` | POST | `Callbacks::RecordWarning` | 204 |
| `/record_ecosystem_versions` | POST | `Callbacks::RecordEcosystemVersions` | 204 |
| `/record_ecosystem_meta` | POST | `Callbacks::RecordEcosystemMeta` | 204 |
| `/record_cooldown_meta` | POST | `Callbacks::RecordCooldownMeta` | 204 |
| `/update_dependency_list` | POST | `Callbacks::UpdateDependencyList` | 204 |
| `/increment_metric` | POST | `Callbacks::IncrementMetric` | 204 |
| `/blocked_versions` | GET | (returns `{ "data": [] }`) | 200 |
| `/mark_as_processed` | PATCH | `Callbacks::MarkAsProcessed` | 204 |
| `/create_dependency_submission` | POST | Not implemented | 501 |

### Payload shapes

All payloads use `{ "data": {...} }` envelope and kebab-case field names (matching upstream `Dependabot::ApiClient`).

**create_pull_request:**

```json
{
  "data": {
    "dependencies": [{"name", "version", "previous-version", "requirements", "previous-requirements", "directory"}],
    "updated-dependency-files": [{"name", "content", "directory", "type", "support_file", "content_encoding", "deleted", "operation", "mode"}],
    "base-commit-sha": "...",
    "commit-message": "...",
    "pr-title": "...",
    "pr-body": "...",
    "dependency-group": null
  }
}
```

**close_pull_request:**

```json
{ "data": { "dependency-names": [...], "reason": "dependency_removed|up_to_date|dependency_group_empty|update_no_longer_possible" } }
```

**record_update_job_error:**

```json
{ "data": { "error-type": "...", "error-details": {...} } }
```

**mark_as_processed:**

```json
{ "data": { "base-commit-sha": "..." } }
```

Full payload reference in upstream `Dependabot::ApiClient` (`tmp/dependabot-core/updater/lib/dependabot/api_client.rb`).

### Key normalization

Internal helper translates kebab-case payload keys to snake_case at the API boundary so callback services receive idiomatic Ruby hashes:

```ruby
def normalized_payload
  deep_kebab_to_snake(declared_params[:data])
end
```

Callback services accept `dependency_names`, `base_commit_sha`, `updated_dependency_files`, etc.

### Error handling

```ruby
rescue_from Gitlab::Mr::DependencyFileNotSupported do |e|
  # Body literally contains "The request contains invalid or unauthorized changes"
  # to satisfy upstream INVALID_REQUEST_MSG check.
end
rescue_from Gitlab::Mr::ApiError do |e|
  error!({ error: e.message }, 500)   # Upstream retries up to 3 times
end
rescue_from StandardError do |e|
  Sentry.capture_exception(e) if defined?(Sentry)
  error!({ error: "Internal server error" }, 500)
end
```

Upstream `ApiClient` retries on 5xx + Excon socket/timeout/SSL errors (3 attempts, 3-10s jitter). 4xx fails fast.

### Idempotency

| Endpoint | Idempotent? |
|---|---|
| create_pull_request | No (duplicate row creation; MergeRequest uniqueness constraint catches this at DB layer) |
| update_pull_request | Yes |
| close_pull_request | Yes |
| record_* | Yes (rows appended; duplicate events acceptable) |
| mark_as_processed | Yes (second call sees terminal status, no-ops) |


## Deployment

### Wrapper script

`containers/dependabot-entrypoint`:

```bash
#!/usr/bin/env bash
set -euo pipefail

: "${DEPENDABOT_JOB_ID:?required}"
: "${DEPENDABOT_JOB_TOKEN:?required}"
: "${DEPENDABOT_API_URL:?required}"
: "${DEPENDABOT_JOB_PATH:?required}"

cd /home/dependabot/app
bundle exec rake dependabot:build_job_json

cd /home/dependabot/dependabot-updater
exec bin/run "$@"
```

Wrapper exits non-zero on any failure. `JobJsonTask` posts `record_update_job_error` to the API on failure before re-raising. Orchestrator treats absent-`mark_as_processed` exits as `system_failure` regardless.

### Image build

`Dockerfile.ecosystem` production stage:

```dockerfile
COPY --chown=dependabot:dependabot containers/dependabot-entrypoint /usr/local/bin/dependabot-entrypoint
RUN chmod +x /usr/local/bin/dependabot-entrypoint
ENTRYPOINT ["/usr/local/bin/dependabot-entrypoint"]
CMD ["update_files"]
```

Existing `ENTRYPOINT ["bundle", "exec"]` removed.

Requires `/home/dependabot/dependabot-updater/bin/run` to exist in the base image. Verify in core-images bases; if missing, copy from upstream tarball in a builder stage.

Nuget unaffected: nuget's PowerShell `bin/run` reads `$env:DEPENDABOT_JOB_PATH` identically to Ruby `bin/run`. Same wrapper works.

### docker-compose

`x-updater` section adds default `DEPENDABOT_JOB_PATH`:

```yaml
x-updater:
  network_mode: "host"
  environment:
    SETTINGS__APP_COMPONENT: updater
    DEPENDABOT_JOB_PATH: /tmp/dependabot/job.json
    <<: *environment_variables
```

Per-run env (DEPENDABOT_JOB_ID, DEPENDABOT_JOB_TOKEN, DEPENDABOT_API_URL, BUILDER_*) is injected dynamically into the generated compose-yml by `Container::Compose::Runner` (same mechanism as today's `updater_env`).

`AppConfig.internal_api_url` defaults to `"http://localhost:3000/api/internal"` (host network). Configurable via `SETTINGS__INTERNAL_API_URL`.

Sanitization list (`Container::Compose::Runner#sanitized_compose_conf`) gains `DEPENDABOT_JOB_TOKEN`.

### Kubernetes

Pod template changes (operator-applied, reference shipped in `kube/updater-pod-template.yaml`):

1. Drop `command: [bundle, exec, rake, ...]`. Image ENTRYPOINT runs the wrapper.
2. Set `args: ["update_files"]`.
3. Add DEPENDABOT_* env vars (via `%<...>s` template substitution).
4. Ensure updater pod can reach web service (`http://<web-service>.<namespace>.svc.cluster.local:3000/api/internal`).

`Container::Kubernetes::Runner#template_args` gains entries for `job_id`, `job_token`, `api_url`. `sanitized_updater_template` adds `DEPENDABOT_JOB_TOKEN`.

### Rake (test) mode

`Container::Rake::Runner` execs upstream `bin/run` from `UpdaterConfig.local_updater_path` (default: `Rails.root.join("tmp/dependabot-core/updater")`). Internal API serves via in-process Puma instance bound to a known port. Same env contract as production.

End-to-end tests run real upstream code against the real internal API, with `RunStore::InMemory` backing in standalone mode and `RunStore::Persistent` (testcontainers Postgres) in service mode.


## Rollout plan

Strangler-fig branch with atomic cutover. Phases ordered to keep the app fully working at every commit on the branch (new code is dead code until cutover).

### Phase 1 — Internal API skeleton

- DB migrations: `update_runs` new columns; `update_warnings` table; AR encryption setup.
- `Update::Run` / `Update::Warning` model changes.
- `Updater::RunStore::Persistent` implementation.
- `Internal::Api` mount with all endpoints stubbed (204 responses, no business logic).
- `JobTokenAuth` concern.
- Unit specs for everything in isolation.

App unchanged in behavior.

### Phase 2 — Job.json generation in container

- `Updater::JobJsonBuilder` service.
- `Dependabot::Updater::JobJsonTask`, `BuilderContext::ServiceContext`, `BuilderContext::StandaloneContext`.
- `dependabot:build_job_json` rake task.
- `Github::Vulnerabilities::LocalStore` cache backend change.
- Wrapper script `containers/dependabot-entrypoint`.
- `Dockerfile.ecosystem` ENTRYPOINT change.
- Specs covering full upstream schema mapping.

App still unchanged — wrapper exists but isn't reachable through current rake-task flow.

### Phase 3 — New MR pipeline

- `Gitlab::Mr::CreateFromChange`, `UpdateFromChange`, `Close`.
- All `Updater::Callbacks::*` services.
- Wire callbacks into API endpoint handlers.
- Per-feature parity checklist drawn from auditing current `Dependabot::MergeRequest::CreateService` (assignees, reviewers, labels, milestones, approvers, commit messages, MR templates).
- Specs against fixture upstream payloads.

App still unchanged — new MR pipeline reachable only via internal API, which has no producer yet.

### Phase 4 — Container orchestrator rewrite

- `Container::Orchestrator` new signature.
- `Container::Compose::Runner`, `Kubernetes::Runner`, `Rake::Runner` changes.
- docker-compose.yml + k8s pod template updates.
- Specs covering env-var construction.

After Phase 4 the new flow is reachable end-to-end behind feature flag (`UpdaterConfig.use_upstream_flow?` default false).

### Phase 5 — Cutover

- `UpdateRunnerJob`, `VulnerabilityUpdateJob` rewritten to use new flow unconditionally.
- `PostUpdateHooksJob` introduced.
- Feature flag deleted.
- Standalone-mode bits: `Updater::CallbackServer`, `RunStore::InMemory`, `RunStoreMiddleware`, standalone rake task rewrite.
- Standalone-mode integration spec via `Container::Rake::Runner`.

### Phase 6 — Cleanup

Delete:
- `Dependabot::Update::Base/Runner/Checker/RuleHandler`
- `Dependabot::Update::ServiceMode/*`
- `Dependabot::Files::Fetcher/Parser/Updater`
- `Dependabot::JobJsonCreator`
- `Dependabot::MergeRequest::CreateService/RecreateService`
- `Job::Triggers::*`
- `AppConfig#integrated?` and its 6 call sites
- `if AppConfig.app_component == "updater"` branches in `lib/tasks/dependabot.rake`
- Obsolete specs

### Phase 7 — Validation

- Full test suite (`--tag system`, `--tag standalone`).
- Manual smoke against fixture GitLab project: MR creation, update PR, close PR, error, warning, container crash.
- Real nuget update to validate cross-language wrapper.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| MR pipeline feature regression (deepest GitLab integration surface) | Per-feature checklist in Phase 3; spec each against fixture payload; manual smoke with assignees/reviewers/labels/milestones/approvers in Phase 7. |
| Long-lived branch drift | Weekly rebase. Phase boundaries are natural rebase points. |
| Operators with custom k8s pod templates | Documented env-var additions in CHANGELOG with diff against reference template. Migration script provided. |
| Operators with docker-compose overrides | Documented env-var additions. Mechanical merge. |
| Standalone-mode users scripting rake tasks | Public rake CLI surface (`dependabot:update[...]`) preserved. Internal change only. CHANGELOG entry. |
| Existing `Update::Run` rows | New columns have defaults. Old rows display correctly with nil/empty new fields. |
| GitHub Advisory cache staleness | `Rails.cache` with 1h TTL is better than today's per-process `RequestStore` window. SolidCache shared across containers in service mode. |
| Internal API exposure if `web` publicly accessible | Bearer-token middleware. Tokens per-run, encrypted at rest, cleared on finalize. Defense in depth: document firewalling `/api/internal` via ingress. |
| Updater container DB access (service mode) | Already required by current `ServiceMode::Runner` for project/config lookup. No new requirement. |
| Image entrypoint change breaks debug `docker run` invocations | `--entrypoint=""` standard escape hatch documented. |
| Rake task failure visibility | `JobJsonTask` posts `record_update_job_error` itself before re-raising. Orchestrator safety net handles cases where even error reporting fails. |
| Container start-up latency from bundle exec rake | Bootsnap precompiled (`Dockerfile.ecosystem` line 60). Cold start ~2-3s. Acceptable. |

## Documentation deliverables

- `CHANGELOG.md`: architecture change, env-var additions, k8s pod template diff.
- `docs/development/architecture.md` (new): the design as reference.
- `docs/config/environment.md`: new `SETTINGS__INTERNAL_API_URL`, `SETTINGS__LOCAL_UPDATER_PATH`.
- `docs/operations/upgrade-X.Y.md` (new): operator upgrade guide.
- `kube/updater-pod-template.yaml`: updated reference template.

## Open questions

None at design time. Surfaced during brainstorming and resolved:

- Standalone-mode run lookup: `RunStore` abstraction with `InMemory` backend.
- TOCTOU between dependency cache and update run: dissolved by passing full-ecosystem advisories to the container and letting upstream `Job#security_advisories_for` filter per-dependency.
- `job.json` size limit: bypassed by building it inside the container with Rails app code.
- Advisory caching: `Rails.cache.fetch` with 1h TTL, shared across containers via SolidCache.

## References

- Upstream updater: `tmp/dependabot-core/updater/`
- Upstream API client: `tmp/dependabot-core/updater/lib/dependabot/api_client.rb`
- Upstream Job: `tmp/dependabot-core/updater/lib/dependabot/job.rb`
- Upstream entrypoints: `tmp/dependabot-core/updater/bin/`
- Nuget custom entrypoint: `tmp/dependabot-core/nuget/Dockerfile`, `tmp/dependabot-core/nuget/updater/main.ps1`
- Dependabot CLI (standalone-mode pattern reference): `tmp/cli/internal/server/api.go`, `tmp/cli/internal/infra/run.go`
