# Upstream-Compatible Architecture Design

**Status:** Draft
**Date:** 2026-05-27
**Scope:** Broad refactor of dependency-update execution to align with upstream `dependabot-core` updater architecture

## Goal

The application runs dependency updates through upstream-compatible updater containers. Each update run builds an upstream-shaped `job.json`, executes `bin/run update_files`, and receives updater results through the internal HTTP callback API.

This architecture provides:

- Upstream entrypoint compatibility for all updater images, including ecosystems with custom `bin/run` launchers such as **nuget**.
- A container-based execution model for service and standalone deployments.
- Repository-local ownership of GitLab branch, merge-request, label, issue, and persistence behavior.
- Upstream ownership of dependency file fetching, parsing, update checking, grouping, and dependency-change generation.

## Scope

- Command support is limited to `update_files`; `update_graph` / Dependency Submission API support is outside this design.
- Public `/api/v2`, Vue frontend routes, and webhook ingress keep their existing contracts.
- GitLab integration remains repository-local and consumes upstream callback payloads through adapter services.
- Ecosystem images are published by this repository on top of upstream base images.

## Current architecture

The updater flow uses these runtime contracts:

- `UpdateRunnerJob` creates an `Update::Run`, stores a per-run encrypted job token, and invokes `Container::Orchestrator`.
- `Container::Orchestrator` launches the updater image through compose or Kubernetes with `DEPENDABOT_JOB_ID`, `DEPENDABOT_JOB_TOKEN`, `DEPENDABOT_API_URL`, and `DEPENDABOT_JOB_PATH`.
- `kube/dependabot-entrypoint` runs `dependabot:setup_certificates`, runs `dependabot:build_job_json`, and then executes `$DEPENDABOT_HOME/dependabot-updater/bin/run update_files`.
- `Dependabot::Job::JsonWriter` writes `job.json`; `Dependabot::Job::JsonBuilder` maps project configuration, credentials, dependency groups, existing pull requests, and security advisory data to the upstream job schema.
- Updater callbacks are served under `/api/internal/update_jobs/:job_id/*` and authenticated by `Internal::Concerns::JobTokenAuth`.
- Callback services mutate `Update::Run`, `Update::Job`, `MergeRequest`, and GitLab resources.
- `PostUpdateHooksJob` runs service-mode GitLab-only follow-up work after `mark_as_processed`.

### Upstream callback contract

The updater container reads `DEPENDABOT_JOB_PATH` and posts results to `DEPENDABOT_API_URL` using `DEPENDABOT_JOB_TOKEN` for auth. Endpoints served by this application:

- `POST /update_jobs/:id/create_pull_request`
- `POST /update_jobs/:id/update_pull_request`
- `PATCH /update_jobs/:id/update_pull_request`
- `POST /update_jobs/:id/close_pull_request`
- `PATCH /update_jobs/:id/close_pull_request`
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
- `POST /update_jobs/:id/create_dependency_submission` (501)

## Architecture decisions

| Area                     | Current design                                                                                                                                                                                                                                      |
| ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Execution model          | Dependency updates run through updater containers.                                                                                                                                                                                                  |
| Commands                 | `update_files` is the supported updater command.                                                                                                                                                                                                    |
| Internal API placement   | Internal callbacks are served under `/api/internal` with separate bearer-token authentication.                                                                                                                                                      |
| MR pipeline              | GitLab merge-request services consume upstream callback entity shapes directly.                                                                                                                                                                     |
| Scheduling               | `Update::Job` remains the scheduler source of truth; each run translates the job and project configuration to `job.json`.                                                                                                                           |
| GitLab-only features     | Vulnerability issue creation, obsolete vulnerability issue cleanup, and obsolete MR cleanup run as server-side post-update hooks.                                                                                                                   |
| Filtering (allow/ignore) | Allow and ignore configuration is encoded in `job.json` and enforced by upstream `Job#allowed_update?` inside the updater container.                                                                                                                |
| Grouped updates          | Group support uses upstream `dependency-groups`, `existing-group-pull-requests`, and `dependency-group-to-refresh` job fields. Group MR identity is persisted locally.                                                                              |
| Auth model               | `Update::Run` stores an encrypted per-run token. `JobTokenAuth` verifies bearer tokens before callback handlers run.                                                                                                                                |
| Persistence              | `Update::Run` stores callback metadata and run state; `Update::Warning` stores warning callbacks; `Update::Job` stores dependency list data; `MergeRequest` stores group identity and structured dependency metadata. Metrics are routed to Yabeda. |
| `job.json` delivery      | `dependabot:build_job_json` runs inside the updater image and writes `$DEPENDABOT_JOB_PATH`.                                                                                                                                                        |
| Advisory data            | Service mode reads persisted vulnerabilities. Standalone mode reads `Github::Vulnerabilities::LocalStore`. The generated job embeds advisory data so upstream can filter per dependency through `Job#security_advisories_for`.                      |
| Standalone mode          | The standalone rake task launches compose services for a web callback sidecar and updater container. `Updater::RunStore` holds the current unpersisted standalone run in memory in the web sidecar.                                                 |
| Kubernetes template      | Kubernetes updater pod templates are operator-supplied through `UpdaterConfig.updater_template_path`; this repository documents required placeholders and runner substitution values.                                                               |

## Architecture overview

```
Scheduler / Webhook --> Update::Job (AR) --> UpdateRunnerJob (GoodJob)
                                                |
                                                v
   1. Create Update::Run row
   2. Mint per-run DEPENDABOT_JOB_TOKEN (persisted encrypted on Run)
   3. Container::Orchestrator.call(run_id:, project_name:, package_ecosystem:, directory:, config_name:)
                                                |
                                                v
   Container runtime (compose / k8s)
     ENTRYPOINT: /home/dependabot/app/kube/dependabot-entrypoint
       1. cd /home/dependabot/app
       2. bundle exec rake dependabot:setup_certificates
       3. bundle exec rake dependabot:build_job_json
            -> Dependabot::Job::JsonWriter
                 -> Dependabot::Job::JsonBuilder.call(context: ...)
                      -> Dependabot::Job::Context::Service (DB in service mode)
                      -> Dependabot::Job::Context::Standalone (env/config fetcher in standalone)
                 -> writes $DEPENDABOT_JOB_PATH
       4. cd $DEPENDABOT_HOME/dependabot-updater
       5. exec bin/run "$@"   (CMD: update_files)
                                                |
                                  HTTP callbacks |  Bearer DEPENDABOT_JOB_TOKEN
                                                v
   /api/internal/update_jobs/:job_id/*
     auth concern: service mode loads Update::Run from DB; standalone reads Updater::RunStore.instance
     auth concern: verify Bearer token with Update::Run#verify_token
     handlers: Updater::Callbacks::* (one per upstream endpoint)
       - create_pull_request  -> Gitlab::MergeRequest::CreateFromChange
       - update_pull_request  -> Gitlab::MergeRequest::UpdateFromChange
       - close_pull_request   -> Gitlab::MergeRequest::Close
       - record_update_job_error    -> Update::Run#record_failure!
       - record_update_job_warning  -> Update::Run#record_warning!
       - record_ecosystem_versions  -> Update::Run#record_ecosystem_versions!
       - record_ecosystem_meta      -> Update::Run#record_ecosystem_meta!
       - record_cooldown_meta       -> Update::Run#record_cooldown_meta!
       - update_dependency_list     -> Update::Job#update!(dependencies:, dependency_files:)
       - increment_metric           -> Yabeda
       - mark_as_processed          -> Update::Run#finalize!, enqueue PostUpdateHooksJob
                                                |
                                                v
   PostUpdateHooksJob (service mode) / inline (standalone)
     - VulnerabilityIssueCreation
     - ObsoleteVulnerabilityIssueCleanup
     - ObsoleteMrCleanup
```

### Standalone mode

```
$ rake dependabot:update[project,ecosystem,dir]
    |
    v
Container::Orchestrator
    | DEPENDABOT_API_URL=http://web:3000/api/internal
    | DEPENDABOT_JOB_ID=1
    | DEPENDABOT_JOB_TOKEN=<generated>
    | STANDALONE_PROJECT_NAME, STANDALONE_PACKAGE_ECOSYSTEM, ... (in env)
    v
docker compose run updater update_files
    | starts web sidecar first
    | web sidecar runs Rails in standalone env with routes limited to Internal::API
    | config/puma.rb after_booted initializes Updater::RunStore from env
    v
[ updater container, same image entrypoint as service mode ]
    | callbacks to web sidecar internal API
    v
Internal API updates the in-memory run and related objects
    |
    v
On container exit: compose teardown; rake exits 0 only when the updater flow succeeds
```

Standalone callback handling runs in the compose-managed Rails web sidecar with routes limited to the internal API.

## Components

### Runtime components

| Component                                                | Type               | Path                                                                       | Purpose                                                                                         |
| -------------------------------------------------------- | ------------------ | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `Dependabot::Job::JsonBuilder`                           | ApplicationService | `app/services/dependabot/job/json_builder.rb`                              | Builds upstream-shaped `job.json` Hash from project/configuration/run context.                  |
| `Updater::RunStore`                                      | Class              | `app/services/updater/run_store.rb`                                        | Minimal standalone singleton that holds the current unpersisted `Update::Run` in memory.        |
| `Internal::API`                                          | Grape API          | `app/api/internal/api.rb`                                                  | Root of internal API.                                                                           |
| `Internal::UpdateJobs`                                   | Grape API          | `app/api/internal/update_jobs.rb`                                          | Callback endpoints.                                                                             |
| `Internal::Concerns::JobTokenAuth`                       | Grape concern      | `app/api/internal/concerns/job_token_auth.rb`                              | Bearer-token before filter.                                                                     |
| `Updater::Callbacks::CreatePullRequest`                  | ApplicationService | `app/services/updater/callbacks/create_pull_request.rb`                    | Translates upstream payload to `Gitlab::MergeRequest::CreateFromChange`.                        |
| `Updater::Callbacks::UpdatePullRequest`                  | ApplicationService | `app/services/updater/callbacks/update_pull_request.rb`                    |                                                                                                 |
| `Updater::Callbacks::ClosePullRequest`                   | ApplicationService | `app/services/updater/callbacks/close_pull_request.rb`                     |                                                                                                 |
| `Updater::Callbacks::RecordError`                        | ApplicationService | `app/services/updater/callbacks/record_error.rb`                           |                                                                                                 |
| `Updater::Callbacks::RecordWarning`                      | ApplicationService | `app/services/updater/callbacks/record_warning.rb`                         |                                                                                                 |
| `Updater::Callbacks::RecordEcosystemVersions`            | ApplicationService | `app/services/updater/callbacks/record_ecosystem_versions.rb`              |                                                                                                 |
| `Updater::Callbacks::RecordEcosystemMeta`                | ApplicationService | `app/services/updater/callbacks/record_ecosystem_meta.rb`                  |                                                                                                 |
| `Updater::Callbacks::RecordCooldownMeta`                 | ApplicationService | `app/services/updater/callbacks/record_cooldown_meta.rb`                   |                                                                                                 |
| `Updater::Callbacks::UpdateDependencyList`               | ApplicationService | `app/services/updater/callbacks/update_dependency_list.rb`                 | Persists callback `dependencies` and `dependency_files` to `Update::Job`.                       |
| `Updater::Callbacks::IncrementMetric`                    | ApplicationService | `app/services/updater/callbacks/increment_metric.rb`                       | Routes to Yabeda.                                                                               |
| `Updater::Callbacks::MarkAsProcessed`                    | ApplicationService | `app/services/updater/callbacks/mark_as_processed.rb`                      | Finalizes run, enqueues PostUpdateHooksJob.                                                     |
| `Gitlab::MergeRequest::CreateFromChange`                 | ApplicationService | `app/services/gitlab/merge_request/create_from_change.rb`                  | Consumes upstream `create_pull_request` payload, creates GitLab MR.                             |
| `Gitlab::MergeRequest::UpdateFromChange`                 | ApplicationService | `app/services/gitlab/merge_request/update_from_change.rb`                  |                                                                                                 |
| `Gitlab::MergeRequest::Close`                            | ApplicationService | `app/services/gitlab/merge_request/close.rb`                               |                                                                                                 |
| `Updater::GroupedRefreshScheduler`                       | ApplicationService | `app/services/updater/grouped_refresh_scheduler.rb`                        | Finds currently open grouped MRs and enqueues explicit targeted refresh runs at scheduler time. |
| `PostUpdateHooksJob`                                     | GoodJob            | `app/jobs/post_update_hooks_job.rb`                                        | Runs the three GitLab-only post-hooks asynchronously.                                           |
| `Updater::PostUpdate::VulnerabilityIssueCreation`        | ApplicationService | `app/services/updater/post_update/vulnerability_issue_creation.rb`         | Creates GitLab vulnerability issues after updater callbacks.                                    |
| `Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup` | ApplicationService | `app/services/updater/post_update/obsolete_vulnerability_issue_cleanup.rb` | Closes obsolete vulnerability issues after updater callbacks.                                   |
| `Updater::PostUpdate::ObsoleteMrCleanup`                 | ApplicationService | `app/services/updater/post_update/obsolete_mr_cleanup.rb`                  | Closes stale dependency MRs after updater callbacks.                                            |
| `Dependabot::Job::JsonWriter`                            | ApplicationService | `app/services/dependabot/job/json_writer.rb`                               | Invoked by rake task inside container; validates env and writes `$DEPENDABOT_JOB_PATH`.         |
| `Dependabot::Job::Context::Service`                      | Class              | `app/services/dependabot/job/context/service.rb`                           | DB lookup for service-mode job JSON context.                                                    |
| `Dependabot::Job::Context::Standalone`                   | Class              | `app/services/dependabot/job/context/standalone.rb`                        | Env-var driven standalone job JSON context; fetches config from GitLab.                         |
| `Dependabot::Updater::ApiClient`                         | HTTP client        | `lib/dependabot/updater/api_client.rb`                                     | Internal API client helper; not wired into job-json failure handling.                           |
| `dependabot:build_job_json`                              | Rake task          | `lib/tasks/dependabot.rake`                                                | Container-side entrypoint into `Dependabot::Job::JsonWriter`.                                   |
| `dependabot-entrypoint`                                  | Bash script        | `kube/dependabot-entrypoint`                                               | Image ENTRYPOINT. Sets up certs, builds job JSON, then execs `bin/run`.                         |
| `Update::Warning`                                        | AR model           | `app/models/update/warning.rb`                                             | Mirrors `Update::Failure` shape.                                                                |

### Supporting components

| Component                             | Current behavior                                                                                                                                                                                                                                                                      |
| ------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `UpdateRunnerJob`                     | Creates `Update::Run`, invokes `Container::Orchestrator`, records container failures as `system_failure`, and persists worker logs.                                                                                                                                                   |
| `Container::Orchestrator`             | Accepts `(run_id:, project_name:, package_ecosystem:, directory:, config_name:, job_token: nil)`, runs `update_files`, and builds the updater environment.                                                                                                                            |
| `Container::RunnerBase`               | Provides shared `command`, `env_vars`, `project_name`, unique-name, shell, and encoding helpers for container runners.                                                                                                                                                                |
| `Container::Compose::Runner`          | Runs `docker compose run updater update_files`. Standalone includes a web sidecar; service mode prepends `Container::Compose::ServiceMode::Runner` to run only the updater service. Env includes the DEPENDABOT\_\* group and token sanitization.                                     |
| `Container::Kubernetes::Runner`       | Renders the operator pod template with command and DEPENDABOT\_\* placeholders, starts the updater pod, waits for completion, and sanitizes `DEPENDABOT_JOB_TOKEN` in logs.                                                                                                           |
| `Update::Run`                         | Stores `job_token`, `base_commit_sha`, `dependency_names`, `dependency_group_to_refresh`, `ignore_rules`, `security_updates_only`, `ecosystem_versions`, `ecosystem_meta`, and `cooldown_meta`; status enum includes `running`, `success`, `failed`, `warning`, and `system_failure`. |
| `Update::Job`                         | Stores scheduler data plus updater callback data in `dependencies` JSONB and `dependency_files`.                                                                                                                                                                                      |
| `MergeRequest`                        | Stores `dependency_group_name` and `dependency_changes` for grouped PR refresh and upstream existing-PR payloads.                                                                                                                                                                     |
| `Github::Vulnerabilities::LocalStore` | Provides advisory data for standalone job JSON generation.                                                                                                                                                                                                                            |
| `docker-compose.yml`                  | `x-updater` defines updater image defaults, including `DEPENDABOT_JOB_PATH`; per-run env is injected dynamically.                                                                                                                                                                     |
| Kubernetes updater pod template       | Operator-supplied via `UpdaterConfig.updater_template_path`; uses `args: ["%<command>s"]` plus DEPENDABOT\_\* placeholders.                                                                                                                                                           |
| `Dockerfile.ecosystem`                | Uses `/home/dependabot/app/kube/dependabot-entrypoint` as image entrypoint and `update_files` as default command.                                                                                                                                                                     |
| `lib/tasks/dependabot.rake`           | `dependabot:update` calls `Container::Orchestrator` with run id/token and standalone context env. `dependabot:build_job_json` calls `Dependabot::Job::JsonWriter`; `dependabot:setup_certificates` runs in the wrapper before job JSON generation.                                    |

## Data flow (single update, service mode)

Tracing a scheduled regular version update for an npm project.

**Step 0.** `DynamicJobSchedulerJob` observes `Update::Job` with `next_run_at <= now`. Enqueues `UpdateRunnerJob.perform_later(update_job.id)`.

**Step 1.** `UpdateRunnerJob#perform`:

```ruby
update_job = Update::Job.find(update_job_id)
run = update_job.runs.create!(
  status: Update::Run::RUNNING,
  dependency_names: [],
  dependency_group_to_refresh: nil,
  ignore_rules: false,
  security_updates_only: false
)
# run.id is DEPENDABOT_JOB_ID, run.job_token is DEPENDABOT_JOB_TOKEN

Container::Orchestrator.call(
  run_id: run.id,
  project_name: update_job.project.name,
  package_ecosystem: update_job.package_ecosystem,
  directory: update_job.directory,
  config_name: update_job.name
)
```

`Update::Run` is persisted with `status: :running`, encrypted token, and `created_at` as the run start time. Rails `before_create` generates the token. Standalone passes id/token/context env to a compose web sidecar, whose Puma `after_booted` hook initializes the in-memory `Updater::RunStore`.

**Step 2.** `Container::Orchestrator` builds the env hash:

```
DEPENDABOT_JOB_ID    = run.id (service mode) or 1 (standalone rake task)
DEPENDABOT_JOB_TOKEN = run.job_token (service mode) or generated rake-task token (standalone)
DEPENDABOT_API_URL   = #{AppConfig.internal_api_url}/api/internal (service mode) or http://web:3000/api/internal (standalone)
DEPENDABOT_JOB_PATH  = /tmp/dependabot/job.json
```

In standalone mode, additionally `STANDALONE_PROJECT_NAME`, `STANDALONE_PACKAGE_ECOSYSTEM`, `STANDALONE_DIRECTORY`, `STANDALONE_CONFIG_NAME`.

`Compose::Runner.call` launches `docker compose run updater update_files`; service mode prepends a smaller compose runner with only the updater service, while standalone starts a web sidecar first. `Kubernetes::Runner.call` renders the operator template with the command placeholder. Orchestrator blocks on container completion.

**Step 3.** Wrapper script runs inside container:

```bash
bundle exec rake dependabot:setup_certificates
bundle exec rake dependabot:build_job_json
cd $DEPENDABOT_HOME/dependabot-updater
exec bin/run update_files
```

`Dependabot::Job::JsonWriter` executes:

1. Validates `DEPENDABOT_API_URL`, `DEPENDABOT_JOB_ID`, `DEPENDABOT_JOB_PATH`, and `DEPENDABOT_JOB_TOKEN`.
2. In service mode, builds `Dependabot::Job::Context::Service.new(run_id: ENV["DEPENDABOT_JOB_ID"])`, finds `Update::Run`, and walks to `update_job.project.configuration` and the matching config entry.
3. In standalone mode, builds `Dependabot::Job::Context::Standalone` from `STANDALONE_*` env and fetches configuration from GitLab.
4. `Dependabot::Job::JsonBuilder.call(context:)` maps configuration to the upstream job schema (allow -> `allowed-updates`, ignore -> `ignore-conditions`, groups -> `dependency-groups`, registries -> `credentials-metadata`, etc.).
5. Writes JSON to `$DEPENDABOT_JOB_PATH`.

**Step 4.** Upstream `bin/run update_files`:

Current `dependabot-core` keeps `bin/run fetch_files` only as a backward-compatible no-op. `bin/update_files.rb` runs `FileFetcherCommand` first and then passes fetched files into `UpdateFilesCommand`, so `fetch_files` is not a separate precondition for the wrapper.

- Reads `$DEPENDABOT_JOB_PATH`, builds `Dependabot::Job`.
- `FileFetcherCommand#run` clones repo, captures `base_commit_sha`, fetches files.
- Posts `record_ecosystem_versions` callback.
- `UpdateFilesCommand` builds `DependencySnapshot`, fires `update_dependency_list` and `record_ecosystem_meta`.
- Runs the operation selected by upstream `Dependabot::Updater::Operations`.
- For grouped version updates, `GroupUpdateAllVersions` processes `dependency_groups` first. A group produces one merged `DependencyChange` with `dependency_group` set and one `create_pull_request` callback containing `dependency-group`.
- Existing group PRs listed in `existing-group-pull-requests` are skipped by normal group creation; they are refreshed by separate grouped-refresh jobs.
- Remaining ungrouped dependencies run through the normal checker/change flow and fire `create_pull_request` per dependency.
- On errors/warnings: fires `record_update_job_error` / `record_update_job_warning`.
- Finally: fires `mark_as_processed` with `base_commit_sha`.

**Step 5.** Each callback hits `/api/internal/update_jobs/:job_id/<endpoint>`:

- `JobTokenAuth` before filter: service mode finds `Update::Run` by id; standalone returns `Updater::RunStore.instance.find(job_id)` for the current in-memory run.
- Token check calls `Update::Run#verify_token`.
- `Updater::Callbacks::*` service translates payload and applies persistence/GitLab actions directly to `Update::Run`, `Update::Job`, and merge-request services.

**Step 6.** `Updater::Callbacks::MarkAsProcessed`:

1. Persists `base_commit_sha` to `Update::Run`.
2. Computes final status: `success` if zero failures, `failed` otherwise.
3. Sets `run.status`, `run.finished_at`.
4. Enqueues `PostUpdateHooksJob.perform_later(run.id)` in service mode only.
5. Clears `run.job_token` (future callbacks return 401).

**Step 7.** `Container::Orchestrator` observes container exit, runs teardown. `UpdateRunnerJob` returns. If container exited without sending `mark_as_processed`, outer rescue calls `run.fail_with_error!(error)` and sets status to `system_failure`.

**Step 8.** `PostUpdateHooksJob#perform(run_id)` runs:

1. `VulnerabilityIssueCreation.call(run)`
2. `ObsoleteVulnerabilityIssueCleanup.call(run)`
3. `ObsoleteMrCleanup.call(run)`

Each is independent; failures don't block siblings. Standalone mode does not enqueue `PostUpdateHooksJob`.

### Variant: security update

`Dependabot::Job::JsonBuilder` populates `security-advisories` from persisted vulnerabilities in service mode and `Github::Vulnerabilities::LocalStore` in standalone mode. Sets `security-updates-only: true`. Operation class inside container becomes `Operations::CreateSecurityUpdatePullRequest`.

### Variant: single-MR refresh

`UpdateRunnerJob.perform_later(update_job_id, dependency_names: [dep_name])`. `Dependabot::Job::JsonBuilder` sets `updating-a-pull-request: true`, `dependencies: [dep_name]`, and populates `existing-pull-requests` from ungrouped `MergeRequest` AR rows. Operation class becomes `Operations::RefreshVersionUpdatePullRequest`.

### Variant: grouped update and grouped-MR refresh

Normal scheduled jobs include `dependency-groups` from config and `existing-group-pull-requests` from open grouped `MergeRequest` rows. Upstream creates missing group MRs and explicitly skips groups that already have an existing group PR.

Open group MRs are refreshed by separate jobs scheduled explicitly when `DynamicJobSchedulerJob` schedules the normal update job: `UpdateRunnerJob.perform_later(update_job_id, dependency_names: mr.dependency_names, dependency_group_to_refresh: mr.dependency_group_name)`. `JobJsonBuilder` sets `updating-a-pull-request: true`, `dependencies` to the persisted package names, `dependency-group-to-refresh` to the group name, and `existing-group-pull-requests` to persisted group PR dependency sets. Operation class becomes `Operations::RefreshGroupUpdatePullRequest`.

### Variant: standalone mode

Standalone update execution uses this shape:

- Entrypoint is `rake dependabot:update[project_name,package_ecosystem,directory,config_name]`.
- `Container::Compose::Runner` starts a Rails web sidecar and the updater container.
- The standalone Rails environment mounts only the internal API routes.
- `DEPENDABOT_API_URL` is `http://web:3000/api/internal`.
- `DEPENDABOT_JOB_ID` is `1` for the unpersisted in-memory run.
- `STANDALONE_*` env vars are passed to the updater container so `Dependabot::Job::Context::Standalone` can resolve context without DB access.
- The single-run standalone `Updater::RunStore` holds the current run for callback lookup.
- `PostUpdateHooksJob` is not enqueued in standalone mode.
- Process exit code is 0 when the updater container exits successfully and sends `mark_as_processed`; otherwise the rake task exits 1.

### Callback ordering invariants

| Callback                                        | Order                               |
| ----------------------------------------------- | ----------------------------------- |
| `record_ecosystem_versions`                     | Once, after file fetch              |
| `update_dependency_list`                        | Once, before update loop            |
| `record_ecosystem_meta`, `record_cooldown_meta` | Around update loop start            |
| `create/update/close_pull_request`              | Zero or more during loop, any order |
| `record_update_job_error/warning`               | Zero or more, any time              |
| `increment_metric`                              | Zero or more, any time              |
| `mark_as_processed`                             | Always last, exactly once           |

Handlers are idempotent or row-appending; only `mark_as_processed` finalizes state, and second invocations no-op.

## Data model and persistence

### Schema

```
update_runs:
  job_token                   :string  (encrypted via Rails AR encryption)
  base_commit_sha             :string
  dependency_names            :text[]   default: [], null: false
  dependency_group_to_refresh :string
  ignore_rules                :boolean  default: false, null: false
  security_updates_only       :boolean  default: false, null: false
  ecosystem_versions          :jsonb    default: {}, null: false
  ecosystem_meta              :jsonb    default: {}, null: false
  cooldown_meta               :jsonb    default: {}, null: false

update_jobs:
  dependencies              :jsonb  default: [], null: false
  dependency_files          :text[] default: []

update_warnings:
  id                      :bigint
  update_run_id           :bigint  fk -> update_runs, indexed
  warn_type               :string  null: false
  warn_title              :string  null: false
  warn_description        :text    null: false
  created_at, updated_at  :datetime

merge_requests:
  dependency_group_name :string  null: true
  dependency_changes    :jsonb   default: [], null: false
```

`dependency_changes` stores normalized create-payload dependency entries: `name`, `version`, `previous-version`, `directory`, and `removed`. It is the source of truth for `existing-pull-requests` and `existing-group-pull-requests`; display fields (`main_dependency`, `update_from`, `update_to`) remain for API/UI compatibility.

No index on the JSONB columns; they are display-only.

### Models

**`Update::Run`:**

```ruby
class Update::Run < ApplicationRecord
  encrypts :job_token, deterministic: false

  array_attribute :dependency_names, :string, default: []

  has_many :warnings, class_name: "Update::Warning",
           foreign_key: :update_run_id, dependent: :destroy

  enum :status, {
    running: "running",
    success: "success",
    failed: "failed",
    warning: "warning",
    system_failure: "system_failure"
  }

  def verify_token(token); end
  def finalize!(base_commit_sha:, status:); end
  def fail_with_error!(error); end
  def record_failure!(error_type:, error_details:); end
  def record_warning!(warn_type:, warn_title:, warn_description:); end
  def record_ecosystem_versions!(payload); end
  def record_ecosystem_meta!(payload); end
  def record_cooldown_meta!(payload); end
  def record_pull_request!(merge_request); end
end
```

`system_failure` is distinct from `failed`: it represents container abnormal exit (orchestrator-detected) rather than upstream-reported update problems.

**`Update::Job`:** stores the latest updater dependency list callback data in `dependencies` and `dependency_files`.

**`Update::Warning`:** mirrors `Update::Failure`, belongs_to `:run`.

**`MergeRequest`:** grouped rows set `dependency_group_name` and store every callback dependency in `dependency_changes`. `main_dependency` may display the group name for grouped rows, but refresh matching uses `dependency_group_name` plus the structured dependency set.

### RunStore interface

`Updater::RunStore` is used in standalone mode. Service mode uses `Update::Run` directly and fetches current runs from the database per callback request.

```
instance                                         -> store singleton
reset!                                           -> void
create_run!(update_job:, dependency_names:, dependency_group_to_refresh:, ignore_rules:, security_updates_only:, started_at:, id: nil, job_token: nil) -> run
find(job_id)                                     -> current run or nil
run                                              -> current in-memory run
```

`RunStore` has no wrapper mutation API. Callback services mutate `Update::Run` or `Update::Job` directly. Standalone mode stores one unsaved `Update::Run` for the lifetime of the compose web sidecar and accepts the rake-generated job token from `DEPENDABOT_JOB_TOKEN`.

Standalone job JSON generation reads project/config from `STANDALONE_*` env vars through `Dependabot::Job::Context::Standalone`, which calls `Dependabot::Config::Fetcher` directly. The in-memory store backs the callback HTTP path.

### Lifecycle states

```
       create_run!
            v
        running
       / |    \
      v  v     v
 success failed system_failure
```

| From    | To             | Trigger                                                       |
| ------- | -------------- | ------------------------------------------------------------- |
| running | success        | mark_as_processed, zero Update::Failure rows                  |
| running | failed         | mark_as_processed, >=1 failure rows                           |
| running | system_failure | Orchestrator detects container exit without mark_as_processed |

All terminal transitions clear `job_token`.

### Failure / warning / system_failure

| Category        | Source                                | Storage                                                              | Affects status        |
| --------------- | ------------------------------------- | -------------------------------------------------------------------- | --------------------- |
| Update::Failure | `record_update_job_error` callbacks   | row                                                                  | yes -> failed         |
| Update::Warning | `record_update_job_warning` callbacks | row                                                                  | no                    |
| system_failure  | Container abnormal exit               | status + synthetic Update::Failure with error_type "container_crash" | yes -> system_failure |

## Internal API contract

### Mount

```ruby
# app/api/api.rb
mount V2::API unless Rails.env.standalone?
mount Internal::API

# app/api/internal/api.rb
prefix "api"
namespace :internal do
  mount UpdateJobs
end
```

In service mode, internal API serves under `/api/internal/*` on the main web server. In standalone mode, the normal Rails server mounts the API root with only `Internal::API` active.

### Authentication

`Internal::Concerns::JobTokenAuth` — Grape concern with a `before` filter:

```ruby
helpers do
  def current_run
    @current_run ||= if Rails.env.standalone?
                       Updater::RunStore.instance.find(params[:job_id]) || error!("Run not found", 404)
                     else
                       Update::Run.find_by(id: params[:job_id]) || error!("Run not found", 404)
                     end
  end

  def authenticate_job_token!
    token = headers["Authorization"].to_s[/\ABearer (.+)\z/, 1]
    error!("Unauthorized", 401) unless token && current_run.verify_token(token)
  end
end

before { authenticate_job_token! }
```

Service mode fetches the run from the database for each callback. Standalone uses `Updater::RunStore.instance` to return the current in-memory run. Authentication is always delegated to `Update::Run#verify_token`.

Error responses:

- Missing/malformed Authorization header -> 401
- Job not found -> 404
- Token mismatch or run finalized -> 401

### Endpoints

Path prefix: `/api/internal/update_jobs/:job_id`

| Endpoint                           | Method     | Handler                                          | Response        |
| ---------------------------------- | ---------- | ------------------------------------------------ | --------------- |
| `/create_pull_request`             | POST       | `Updater::Callbacks::CreatePullRequest`          | 204 / 400 / 500 |
| `/update_pull_request`             | POST/PATCH | `Updater::Callbacks::UpdatePullRequest`          | 204 / 400 / 500 |
| `/close_pull_request`              | POST/PATCH | `Updater::Callbacks::ClosePullRequest`           | 204 / 400 / 500 |
| `/record_update_job_error`         | POST       | `Updater::Callbacks::RecordError`                | 204             |
| `/record_update_job_unknown_error` | POST       | `Updater::Callbacks::RecordError` + unknown type | 204             |
| `/record_update_job_warning`       | POST       | `Updater::Callbacks::RecordWarning`              | 204             |
| `/record_ecosystem_versions`       | POST       | `Updater::Callbacks::RecordEcosystemVersions`    | 204             |
| `/record_ecosystem_meta`           | POST       | `Updater::Callbacks::RecordEcosystemMeta`        | 204             |
| `/record_cooldown_meta`            | POST       | `Updater::Callbacks::RecordCooldownMeta`         | 204             |
| `/update_dependency_list`          | POST       | `Updater::Callbacks::UpdateDependencyList`       | 204             |
| `/increment_metric`                | POST       | `Updater::Callbacks::IncrementMetric`            | 204             |
| `/blocked_versions`                | GET        | returns `{ "data": [] }`                         | 200             |
| `/mark_as_processed`               | PATCH      | `Updater::Callbacks::MarkAsProcessed`            | 204             |
| `/create_dependency_submission`    | POST       | static 501 response                              | 501             |

### Grouped job JSON

`Dependabot::Job::JsonBuilder` emits upstream group fields exactly as `Dependabot::Job` expects:

```json
{
  "job": {
    "dependency-groups": [
      {
        "name": "production-minor-patch",
        "rules": {
          "patterns": ["*"],
          "exclude-patterns": ["ignored-*"],
          "dependency-type": "production",
          "update-types": ["minor", "patch"],
          "group-by": "dependency-name"
        },
        "applies-to": "version-updates"
      }
    ],
    "existing-group-pull-requests": [
      {
        "dependency-group-name": "production-minor-patch",
        "dependencies": [{ "dependency-name": "rails", "dependency-version": "8.1.0", "directory": "/" }]
      }
    ],
    "dependencies": ["rails"],
    "dependency-group-to-refresh": "production-minor-patch",
    "updating-a-pull-request": true
  }
}
```

Rules keep upstream naming: group `update-types` are `major`, `minor`, and `patch`, while ignore conditions keep `version-update:semver-*`. `dependencies` contains package names for a refresh; `dependency-group-to-refresh` carries the group name. Normal scheduled jobs omit `dependency-group-to-refresh` and include `existing-group-pull-requests` so upstream can skip groups that need separate refresh jobs.

### Payload shapes

All payloads use `{ "data": {...} }` envelope and kebab-case field names (matching upstream `Dependabot::ApiClient`).

**create_pull_request:**

```json
{
  "data": {
    "dependencies": [{"name", "version", "previous-version", "requirements", "previous-requirements", "directory", "removed"}],
    "updated-dependency-files": [{"name", "content", "directory", "type", "support_file", "content_encoding", "deleted", "operation", "mode"}],
    "base-commit-sha": "...",
    "commit-message": "...",
    "pr-title": "...",
    "pr-body": "...",
    "dependency-group": { "name": "production-minor-patch" }
  }
}
```

`dependency-group` is optional for Ruby and may be `null` for NuGet. When present, `Gitlab::MergeRequest::CreateFromChange` persists `dependency_group_name` and structured `dependency_changes`.

**update_pull_request:**

```json
{
  "data": {
    "dependency-names": ["rails", "rack"],
    "updated-dependency-files": [{"name", "content", "directory", "type", "support_file", "content_encoding", "deleted", "operation", "mode"}],
    "base-commit-sha": "...",
    "commit-message": "...",
    "pr-title": "...",
    "pr-body": "...",
    "dependency-group": { "name": "production-minor-patch" }
  }
}
```

Ruby updater payloads do not include `dependency-group` on update; NuGet may include it. The callback accepts it as optional and falls back to the current run's persisted MR metadata.

**close_pull_request:**

```json
{ "data": { "dependency-names": [...], "reason": "dependency_removed|dependencies_removed|dependencies_changed|up_to_date|dependency_group_empty|update_no_longer_possible" } }
```

**record_update_job_error:**

```json
{ "data": { "error-type": "...", "error-details": {...} } }
```

**mark_as_processed:**

```json
{ "data": { "base-commit-sha": "..." } }
```

Payload shapes are captured in this design and in callback request specs. Do not reference external implementation
details that are not shipped in this repository or stable public interfaces.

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
rescue_from Gitlab::MergeRequest::DependencyFileNotSupported do |e|
  # Body literally contains "The request contains invalid or unauthorized changes"
  # to satisfy upstream INVALID_REQUEST_MSG check.
end
rescue_from Gitlab::MergeRequest::ApiError do |e|
  error!({ error: e.message }, 500)   # Upstream retries up to 3 times
end
rescue_from StandardError do |e|
  Sentry.capture_exception(e) if defined?(Sentry)
  error!({ error: "Internal server error" }, 500)
end
```

Upstream `ApiClient` retries on 5xx + Excon socket/timeout/SSL errors (3 attempts, 3-10s jitter). 4xx fails fast.

### Idempotency

| Endpoint            | Idempotent?                                                                              |
| ------------------- | ---------------------------------------------------------------------------------------- |
| create_pull_request | No (duplicate row creation; MergeRequest uniqueness constraint catches this at DB layer) |
| update_pull_request | Yes                                                                                      |
| close_pull_request  | Yes                                                                                      |
| record\_\*          | Yes (rows appended; duplicate events acceptable)                                         |
| mark_as_processed   | Yes (second call sees terminal status, no-ops)                                           |

## Deployment

### Wrapper script

`kube/dependabot-entrypoint`:

```bash
#!/usr/bin/env bash
set -euo pipefail

bundle exec rake dependabot:setup_certificates
bundle exec rake dependabot:build_job_json

cd $DEPENDABOT_HOME/dependabot-updater
exec bin/run "$@"
```

Wrapper exits non-zero on any failure. `Dependabot::Job::JsonWriter` validates required environment variables in Ruby before building `job.json`; missing variables raise a clear Ruby error. Orchestrator treats absent-`mark_as_processed` exits as `system_failure`.

### Image build

`Dockerfile.ecosystem` production stage:

```dockerfile
# Repository is copied into /home/dependabot/app during image build.
ENTRYPOINT ["/home/dependabot/app/kube/dependabot-entrypoint"]
CMD ["update_files"]
```

The base image must provide `/home/dependabot/dependabot-updater/bin/run`. Nuget's PowerShell `bin/run` reads `$env:DEPENDABOT_JOB_PATH` identically to Ruby `bin/run`, so the same wrapper contract applies.

### docker-compose

`x-updater` defines default `DEPENDABOT_JOB_PATH`:

```yaml
x-updater:
  network_mode: "host"
  environment:
    SETTINGS__APP_COMPONENT: updater
    DEPENDABOT_JOB_PATH: /tmp/dependabot/job.json
    <<: *environment_variables
```

Per-run env (DEPENDABOT*JOB_ID, DEPENDABOT_JOB_TOKEN, DEPENDABOT_API_URL, STANDALONE*\*) is injected dynamically into the generated compose-yml by `Container::Compose::Runner`.

`AppConfig.internal_api_url` defaults to `"http://localhost:3000"` and is configurable via `SETTINGS__INTERNAL_API_URL`. Service mode appends `/api/internal` when constructing `DEPENDABOT_API_URL`; standalone uses `http://web:3000/api/internal`.

Sanitization list (`Container::Compose::Runner#sanitized_compose_conf`) gains `DEPENDABOT_JOB_TOKEN`.

### Kubernetes

Operator-supplied pod templates configured through `UpdaterConfig.updater_template_path` must:

1. Use image ENTRYPOINT from `Dockerfile.ecosystem`.
2. Set `args: ["%<command>s"]`.
3. Include DEPENDABOT\_\* env vars via `%<...>s` template substitution.
4. Ensure updater pod can reach web service (`http://<web-service>.<namespace>.svc.cluster.local:3000/api/internal`).

`Container::Kubernetes::Runner#template_args` provides `job_id`, `job_token`, `api_url`, `job_path`, and command values. `sanitized_updater_template` adds `DEPENDABOT_JOB_TOKEN`.

## Validation

Required validation for this architecture:

- Internal API request specs cover all callback endpoints, authentication failures, schema-valid payload fixtures, grouped create/update/close payloads, warning/error recording, dependency-list recording, metric incrementing, blocked versions, and mark-as-processed finalization.
- Job JSON specs cover upstream schema generation, dependency groups, existing pull requests, existing group pull requests, dependency-group refresh, security advisory fields, ignore-rule handling, credentials, source fields, and standalone context.
- Container runner specs cover compose and Kubernetes env-var construction, token sanitization, command rendering, service-mode compose shape, standalone web sidecar shape, and pod-template placeholders.
- Service specs cover `Gitlab::MergeRequest::CreateFromChange`, `UpdateFromChange`, `Close`, callback services, grouped refresh scheduling, `Updater::RunStore`, and post-update hooks.
- Manual smoke covers ungrouped MR creation, grouped MR creation, grouped MR refresh, update PR, close PR, error callback, warning callback, container crash, and a nuget grouped update.

## Risks and mitigations

| Risk                                                                | Mitigation                                                                                                                                                                                                                                        |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MR pipeline feature regression (deepest GitLab integration surface) | Callback and service specs cover assignees, reviewers, approvers, CODEOWNERS users/groups, labels, milestones, commit options, branch naming, command footer, fork target project, auto-merge metadata, dry-run behavior, and error handling.     |
| Grouped update refresh skipped by upstream                          | Persist group identity and dependency sets. Emit `existing-group-pull-requests` for scheduled creation jobs and have `DynamicJobSchedulerJob` enqueue explicit grouped refresh jobs with `dependency-group-to-refresh` for every open grouped MR. |
| Grouped MR branch collisions when target versions change            | Group branch identity uses sorted dependency name/version/removed data. Specs cover branch behavior for changed target versions.                                                                                                                  |
| Operators with custom k8s pod templates                             | `UpdaterConfig.updater_template_path` templates document required command, env, and callback URL placeholders.                                                                                                                                    |
| Operators with docker-compose overrides                             | `x-updater` documents required updater env defaults; `Container::Compose::Runner` injects per-run values.                                                                                                                                         |
| Standalone-mode users scripting rake tasks                          | `dependabot:update[project_name,package_ecosystem,directory,config_name]` remains the standalone CLI surface.                                                                                                                                     |
| Persisted `Update::Run` rows                                        | Nullable/defaulted columns allow historical rows to render with nil or empty callback metadata.                                                                                                                                                   |
| GitHub Advisory cache staleness                                     | `Github::Vulnerabilities::LocalStore` uses `RequestStore` plus `Rails.cache.fetch(cache_key, expires_in: 1.hour)`.                                                                                                                                |
| Internal API exposure if `web` is publicly accessible               | Bearer-token before filter. Tokens are per-run, encrypted at rest, and cleared on finalize. Ingress/firewalling should restrict `/api/internal`.                                                                                                  |
| Updater container DB access in service mode                         | Service-mode job JSON generation uses `Dependabot::Job::Context::Service`, which resolves `Update::Run` and project configuration through the application database.                                                                               |
| Debug `docker run` with image entrypoint                            | `--entrypoint=""` is the standard escape hatch for manual debugging.                                                                                                                                                                              |
| Rake task failure visibility                                        | `Dependabot::Job::JsonWriter` raises clear missing-env errors. Container exits without `mark_as_processed` are recorded as `system_failure` by `UpdateRunnerJob`.                                                                                 |
| Container start-up latency from bundle exec rake                    | Bootsnap precompiles gems and app/lib code in `Dockerfile.ecosystem`; `dependabot:build_job_json` runs inside the updater image before `bin/run`.                                                                                                 |

## Documentation deliverables

- `CHANGELOG.md`: architecture summary, env-var contract, k8s pod template contract.
- `docs/config/environment.md`: `SETTINGS__INTERNAL_API_URL`.
- Kubernetes operators: configured `UpdaterConfig.updater_template_path` templates use the ENTRYPOINT/args/env contract.

## References

- Job JSON contract: captured by `spec/services/updater/job_json_builder_spec.rb`.
- Callback payload contract: captured by `spec/api/internal/update_jobs_spec.rb` and callback fixtures/specs.
- Container command contract: captured by container runner specs and environment variable assertions.
