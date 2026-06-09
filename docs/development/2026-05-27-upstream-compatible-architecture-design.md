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

The updater container exposes a single, well-known entrypoint:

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

In hosted service deployments, a central API receives these callbacks. Standalone mode mirrors the same HTTP contract
with an in-process callback server and in-memory run storage.

### The nuget problem

Nuget updater images may wrap the same entrypoint with ecosystem-specific launchers:

```
COPY --chown=dependabot:dependabot nuget/updater/* $DEPENDABOT_HOME/dependabot-updater/bin/
RUN chmod +x $DEPENDABOT_HOME/dependabot-updater/bin/run
```

The PowerShell entrypoint reads `$env:DEPENDABOT_JOB_PATH` and posts callbacks the same way. It does not honor this app's `rake dependabot:update[...]` invocation. As long as this app drives updates via rake tasks, nuget cannot be supported.

## Decisions

All decisions captured during brainstorming, with rationale:

| Decision                 | Choice                                                                                                                                                                                                                                                       |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Scope                    | Full replace. Remove in-process update path entirely.                                                                                                                                                                                                        |
| Integrated mode          | Dropped. All updates run via container.                                                                                                                                                                                                                      |
| Commands in scope        | `update_files` only. `update_graph` deferred.                                                                                                                                                                                                                |
| Internal API placement   | New namespace `/api/internal`, separate auth.                                                                                                                                                                                                                |
| MR pipeline              | Rewrite to consume upstream entity shapes directly.                                                                                                                                                                                                          |
| Scheduling               | Keep current `Update::Job` AR-based scheduling; translate to `job.json` at run time.                                                                                                                                                                         |
| Cleanup                  | Remove all dead code in the same refactor branch.                                                                                                                                                                                                            |
| GitLab-only features     | Run as post-callback hooks server-side.                                                                                                                                                                                                                      |
| Filtering (allow/ignore) | Encoded in `job.json` and enforced by upstream `Job#allowed_update?` inside the container. `RuleHandler` deleted.                                                                                                                                            |
| Grouped updates          | Fully supported through upstream `dependency-groups`, `existing-group-pull-requests`, and `dependency-group-to-refresh` job fields. Group MR identity is persisted locally.                                                                                  |
| Auth model               | Per-run token persisted on `Update::Run` (encrypted), verified by `JobTokenAuth` before filter.                                                                                                                                                              |
| Persistence              | Add warnings table, ecosystem versions/meta/cooldown JSONB columns to `Update::Run`. Add dependency list fields to `Update::Job`. Add `dependency_group_name` and structured dependency metadata to `MergeRequest`. Metrics routed to Yabeda, not persisted. |
| Sequencing               | Big-bang refactor branch. No cutover flag; old update code is removed in the same branch before validation.                                                                                                                                                  |
| `job.json` delivery      | Built **inside** the container by a rake task (`dependabot:build_job_json`) shipped in the image. No env-var blob, no API-fetch endpoint.                                                                                                                    |
| Advisory caching         | `Github::Vulnerabilities::LocalStore` backed by `Rails.cache` with 1h TTL. Full ecosystem advisory list embedded in `job.json`; container filters per-dependency via upstream `Job#security_advisories_for`.                                                 |
| Standalone mode          | Uses the same Rails server startup as the app, but routes only the internal API. `Updater::RunStore` is a minimal singleton that holds the current unpersisted standalone run in memory.                                                                     |
| Kubernetes template      | Kubernetes updater pod templates are operator-supplied through `UpdaterConfig.updater_template_path`; this repository documents required placeholders but does not ship a canonical template.                                                                |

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
   Container runtime (compose / k8s)
     ENTRYPOINT: /home/dependabot/app/kube/dependabot-entrypoint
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

### Standalone mode delta

```
$ rails server -e standalone
    |
    v
Routes mount API only at /
    | Internal::API available at /api/internal
    | Updater::RunStore.instance holds one current in-memory run
    v
$ rake dependabot:update[project,ecosystem,dir]
    |
    v
Container::Orchestrator
    | DEPENDABOT_API_URL=AppConfig.internal_api_url
    | DEPENDABOT_JOB_ID=current when run is unpersisted
    | STANDALONE_PROJECT_NAME, STANDALONE_PACKAGE_ECOSYSTEM, ... (in env)
    v
[ updater container, identical to service mode ]
    | callbacks to already-running standalone Rails server
    v
Internal API updates the in-memory run and related objects
    |
    v
On container exit: reset RunStore, exit(success ? 0 : 1)
```

Standalone no longer starts an embedded callback server. It uses the normal Rails server with routes limited to the internal API.

## Components

### New components

| Component                                                | Type               | Path                                                                       | Purpose                                                                                         |
| -------------------------------------------------------- | ------------------ | -------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `Updater::JobJsonBuilder`                                | ApplicationService | `app/services/updater/job_json_builder.rb`                                 | Builds upstream-shaped `job.json` Hash from project/configuration/run context.                  |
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
| `Dependabot::Updater::JobJsonTask`                       | Task object        | `lib/dependabot/updater/job_json_task.rb`                                  | Invoked by rake task inside container.                                                          |
| `Dependabot::Updater::BuilderContext`                    | Factory            | `lib/dependabot/updater/builder_context.rb`                                | Resolves run context from DB (service) or env (standalone).                                     |
| `Dependabot::Updater::BuilderContext::ServiceContext`    | Class              | `lib/dependabot/updater/builder_context/service_context.rb`                | DB lookup.                                                                                      |
| `Dependabot::Updater::BuilderContext::StandaloneContext` | Class              | `lib/dependabot/updater/builder_context/standalone_context.rb`             | Env-var driven.                                                                                 |
| `Dependabot::Updater::ApiClient`                         | HTTP client        | `lib/dependabot/updater/api_client.rb`                                     | Used by `JobJsonTask` to POST early-failure errors.                                             |
| `dependabot:build_job_json`                              | Rake task          | `lib/tasks/dependabot.rake`                                                | Container-side entrypoint into `JobJsonTask`.                                                   |
| `dependabot-entrypoint`                                  | Bash script        | `kube/dependabot-entrypoint`                                               | Image ENTRYPOINT. Runs rake task, then execs `bin/run`.                                         |
| `Update::Warning`                                        | AR model           | `app/models/update/warning.rb`                                             | Mirrors `Update::Failure` shape.                                                                |

### Modified components

| Component                             | Change                                                                                                                                                                                                                                                          |
| ------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `UpdateRunnerJob`                     | Rewritten to create `Update::Run` directly and call `Container::Orchestrator`. No more in-process update logic.                                                                                                                                                 |
| `Container::Orchestrator`             | New signature `(run:, project:, package_ecosystem:, command: "update_files")`. Builds env hash for the wrapper.                                                                                                                                                 |
| `Container::RunnerBase`               | Drops `rake_task` helper. Adds `command`/`env_vars` accessors.                                                                                                                                                                                                  |
| `Container::Compose::Runner`          | Container `command:` becomes `["update_files"]`. Env includes the DEPENDABOT\_\* group. Sanitization extended for `DEPENDABOT_JOB_TOKEN`.                                                                                                                       |
| `Container::Kubernetes::Runner`       | Pod template `args:` becomes `["update_files"]`. Same env additions. Same sanitization additions.                                                                                                                                                               |
| `Update::Run`                         | New columns: `job_token` (encrypted), `base_commit_sha`, `ignore_rules`, `ecosystem_versions` (jsonb), `ecosystem_meta` (jsonb), `cooldown_meta` (jsonb). String-backed status enum adds `system_failure`. Owns run mutation helpers and has_many :warnings.    |
| `Update::Job`                         | Adds `dependencies` JSONB and keeps `dependency_files`; both are populated by `Updater::Callbacks::UpdateDependencyList`.                                                                                                                                       |
| `MergeRequest`                        | Adds nullable `dependency_group_name` and JSONB `dependency_changes` so grouped PRs can be refreshed and matched using upstream's group-name + dependency-set rules.                                                                                            |
| `Github::Vulnerabilities::LocalStore` | Inner `RequestStore` preserved; outer wrap via `Rails.cache.fetch(key, expires_in: 1.hour)` so cache survives across runs and across updater containers.                                                                                                        |
| `docker-compose.yml`                  | `x-updater` adds `DEPENDABOT_JOB_PATH` default; per-run env injected dynamically.                                                                                                                                                                               |
| Kubernetes updater pod template       | Operator-supplied via `UpdaterConfig.updater_template_path`; drops rake command and adds `args: [update_files]` plus DEPENDABOT\_\* placeholders.                                                                                                               |
| `Dockerfile.ecosystem`                | Uses the repository entrypoint script at `kube/dependabot-entrypoint` and replaces ENTRYPOINT.                                                                                                                                                                  |
| `lib/tasks/dependabot.rake`           | Standalone `dependabot:update` rewritten to create the in-memory run and call Orchestrator against the already-running standalone internal API. The `if AppConfig.app_component == "updater"` branches are deleted. New `dependabot:build_job_json` task added. |

### Deleted components

| Component                                                                                             | Reason                                                            |
| ----------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------- |
| `Dependabot::Update::Base`                                                                            | Replaced by container-driven flow.                                |
| `Dependabot::Update::Runner`                                                                          | Same.                                                             |
| `Dependabot::Update::Checker`                                                                         | Upstream `UpdateChecker` runs in container.                       |
| `Dependabot::Update::RuleHandler`                                                                     | Filtering owned by upstream `Job#allowed_update?` via `job.json`. |
| `Dependabot::Update::ServiceMode::Runner`, `ServiceMode::Checker`                                     | No more service-mode split.                                       |
| `Dependabot::Update::Operations::ServiceMode::*`                                                      | Same.                                                             |
| `Dependabot::Files::Fetcher`, `Files::Parser`, `Files::Updater`                                       | Upstream code runs in container.                                  |
| `Dependabot::JobJsonCreator`                                                                          | Replaced by `Updater::JobJsonBuilder` (full schema).              |
| `Dependabot::MergeRequest::CreateService`                                                             | Replaced by `Gitlab::MergeRequest::CreateFromChange`.             |
| `Dependabot::MergeRequest::RecreateService`                                                           | Subsumed by `Gitlab::MergeRequest::UpdateFromChange`.             |
| `Dependabot::MergeRequest::ServiceMode::CreateService`                                                | No more split.                                                    |
| `Job::Triggers::DependencyUpdate`, `SingleDependencyUpdate`, `MergeRequestRecreate`, `ServiceMode::*` | Replaced by direct `UpdateRunnerJob` enqueue.                     |
| `AppConfig#integrated?` + 6 call sites                                                                | Mode dropped.                                                     |
| In-container `dependabot:update`, `dependabot:update_single_dependency` rake task branches            | Replaced by the updater image entrypoint contract.                |

### Untouched

- `Configuration` model + `.dependabot.yml` parsing.
- `Project` AR model.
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
run = update_job.runs.create!(
  status: Update::Run::RUNNING,
  dependency_names: [],
  dependency_group_to_refresh: nil,
  ignore_rules: false,
  security_updates_only: false
)
# run.id is DEPENDABOT_JOB_ID, run.job_token is DEPENDABOT_JOB_TOKEN

Container::Orchestrator.call(
  run: run,
  project: update_job.project,
  package_ecosystem: update_job.package_ecosystem,
  command: "update_files"
)
```

`Update::Run` now exists with `status: :running`, encrypted token, `started_at`. Rails `before_create` generates the token. Standalone builds the same model in memory and calls `generate_job_token` before launching the container.

**Step 2.** `Container::Orchestrator` builds the env hash:

```
DEPENDABOT_JOB_ID    = run.id (service mode) or current (unpersisted standalone)
DEPENDABOT_JOB_TOKEN = run.job_token (decrypted)
DEPENDABOT_API_URL   = AppConfig.internal_api_url
DEPENDABOT_JOB_PATH  = /tmp/dependabot/job.json
```

In standalone mode, additionally `STANDALONE_PROJECT_NAME`, `STANDALONE_PACKAGE_ECOSYSTEM`, `STANDALONE_DIRECTORY`, `STANDALONE_CONFIG_NAME`.

`Compose::Runner.call` (or `Kubernetes::Runner.call`) launches the container with `command: ["update_files"]`. Orchestrator blocks on container completion.

**Step 3.** Wrapper script runs inside container:

```bash
# Dockerfile sets WORKDIR to /home/dependabot/app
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
4. Enqueues `PostUpdateHooksJob.perform_later(run.id)`.
5. Clears `run.job_token` (future callbacks return 401).

**Step 7.** `Container::Orchestrator` observes container exit, runs teardown. `UpdateRunnerJob` returns. If container exited without sending `mark_as_processed`, outer rescue calls `run.fail_with_error!(error)` and sets status to `system_failure`.

**Step 8.** `PostUpdateHooksJob#perform(run_id)` runs:

1. `VulnerabilityIssueCreation.call(run)`
2. `ObsoleteVulnerabilityIssueCleanup.call(run)`
3. `ObsoleteMrCleanup.call(run)`

Each is independent; failures don't block siblings. Standalone mode skips per existing `AppConfig.standalone?` guards.

### Variant: security update

`JobJsonBuilder` populates `security_advisories` via `Github::Vulnerabilities::LocalStore` (now cached in `Rails.cache`, 1h TTL). Sets `security_updates_only: true`. Operation class inside container becomes `Operations::CreateSecurityUpdatePullRequest`.

### Variant: single-MR refresh

`UpdateRunnerJob.perform_later(update_job_id, dependency_names: [dep_name])`. `JobJsonBuilder` sets `updating_a_pull_request: true`, `dependencies: [dep_name]`, populates `existing_pull_requests` from ungrouped `MergeRequest` AR rows. Operation class becomes `Operations::RefreshVersionUpdatePullRequest`.

### Variant: grouped update and grouped-MR refresh

Normal scheduled jobs include `dependency-groups` from config and `existing-group-pull-requests` from open grouped `MergeRequest` rows. Upstream creates missing group MRs and explicitly skips groups that already have an existing group PR.

Open group MRs are refreshed by separate jobs scheduled explicitly when `DynamicJobSchedulerJob` schedules the normal update job: `UpdateRunnerJob.perform_later(update_job_id, dependency_names: mr.dependency_names, dependency_group_to_refresh: mr.dependency_group_name)`. `JobJsonBuilder` sets `updating-a-pull-request: true`, `dependencies` to the persisted package names, `dependency-group-to-refresh` to the group name, and `existing-group-pull-requests` to persisted group PR dependency sets. Operation class becomes `Operations::RefreshGroupUpdatePullRequest`.

### Variant: standalone mode

Same as above except:

- Entrypoint is `rake dependabot:update[...]` instead of GoodJob.
- The standalone Rails environment mounts only the internal API routes.
- `DEPENDABOT_API_URL` points at the already-running standalone server.
- `DEPENDABOT_JOB_ID` is `current` for the unpersisted in-memory run.
- `STANDALONE_*` env vars are passed to the container so its `JobJsonTask` can resolve context without DB access.
- The single-run standalone `Updater::RunStore` holds the current run for callback lookup.
- Post-hooks run inline.
- Process exit code is 0 if run finalized as success, 1 otherwise.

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

### Schema changes

```
update_runs:
  + job_token                   :string  (encrypted via Rails AR encryption)
  + base_commit_sha             :string
  + dependency_names            :text[]   default: [], null: false
  + dependency_group_to_refresh :string
  + ignore_rules                :boolean  default: false, null: false
  + security_updates_only       :boolean  default: false, null: false
  + ecosystem_versions          :jsonb    default: {}
  + ecosystem_meta              :jsonb    default: {}
  + cooldown_meta               :jsonb    default: {}

update_jobs:
  + dependencies              :jsonb  default: [], null: false

update_warnings (NEW):
  id                      :bigint
  update_run_id           :bigint  fk -> update_runs, indexed
  warn_type               :string  null: false
  warn_title              :string  null: false
  warn_description        :text    null: false
  created_at, updated_at  :datetime

merge_requests:
  + dependency_group_name :string  null: true
  + dependency_changes    :jsonb   default: [], null: false
```

`dependency_changes` stores normalized create-payload dependency entries: `name`, `version`, `previous-version`, `directory`, and `removed`. It is the source of truth for `existing-pull-requests` and `existing-group-pull-requests`; display fields (`main_dependency`, `update_from`, `update_to`) remain for API/UI compatibility.

No index on the JSONB columns; they are display-only.

### Model changes

**`Update::Run`:**

```ruby
class Update::Run < ApplicationRecord
  encrypts :job_token, deterministic: false

  array_attribute :dependency_names, :string, default: []

  has_many :warnings, class_name: "Update::Warning",
           foreign_key: :update_run_id, dependent: :destroy

  enum :status, { running: "running", success: "success", failed: "failed", system_failure: "system_failure" }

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

`Updater::RunStore` exists only for standalone mode. Service mode uses `Update::Run` directly and fetches current runs from the database per callback request.

```
instance                                         -> store singleton
reset!                                           -> void
create_run!(update_job:, dependency_names:, dependency_group_to_refresh:, ignore_rules:, security_updates_only:, started_at:) -> run
find(job_id)                                     -> current run or nil
run                                              -> current in-memory run
```

`RunStore` has no wrapper mutation API. Callback services mutate `Update::Run` or `Update::Job` directly. Standalone mode stores one unsaved `Update::Run` for the lifetime of a rake invocation and calls `generate_job_token` before the container starts.

Standalone mode containers do **not** consult the in-memory run store during `JobJsonTask` — they read project/config from `STANDALONE_*` env vars and call `Dependabot::Config::Fetcher` directly. The in-memory store backs only the callback HTTP path.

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
mount V2::Api       => "/v2"
mount Internal::API => "/internal"
```

In service mode, internal API serves under `/api/internal/*` on the main web server. In standalone mode, the normal Rails server mounts only the internal API endpoint.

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
    token = parse_bearer_token(headers["Authorization"])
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

| Endpoint                           | Method | Handler                                 | Response        |
| ---------------------------------- | ------ | --------------------------------------- | --------------- |
| `/create_pull_request`             | POST   | `Callbacks::CreatePullRequest`          | 204 / 400 / 422 |
| `/update_pull_request`             | POST   | `Callbacks::UpdatePullRequest`          | 204 / 400       |
| `/close_pull_request`              | POST   | `Callbacks::ClosePullRequest`           | 204 / 400       |
| `/record_update_job_error`         | POST   | `Callbacks::RecordError`                | 204             |
| `/record_update_job_unknown_error` | POST   | `Callbacks::RecordError` (unknown=true) | 204             |
| `/record_update_job_warning`       | POST   | `Callbacks::RecordWarning`              | 204             |
| `/record_ecosystem_versions`       | POST   | `Callbacks::RecordEcosystemVersions`    | 204             |
| `/record_ecosystem_meta`           | POST   | `Callbacks::RecordEcosystemMeta`        | 204             |
| `/record_cooldown_meta`            | POST   | `Callbacks::RecordCooldownMeta`         | 204             |
| `/update_dependency_list`          | POST   | `Callbacks::UpdateDependencyList`       | 204             |
| `/increment_metric`                | POST   | `Callbacks::IncrementMetric`            | 204             |
| `/blocked_versions`                | GET    | (returns `{ "data": [] }`)              | 200             |
| `/mark_as_processed`               | PATCH  | `Callbacks::MarkAsProcessed`            | 204             |
| `/create_dependency_submission`    | POST   | Not implemented                         | 501             |

### Grouped job JSON

`JobJsonBuilder` emits upstream group fields exactly as `Dependabot::Job` expects:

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

# Dockerfile sets WORKDIR to /home/dependabot/app
bundle exec rake dependabot:build_job_json

cd /home/dependabot/dependabot-updater
exec bin/run "$@"
```

Wrapper exits non-zero on any failure. `JobJsonTask` validates required environment variables in Ruby before building `job.json`; missing variables raise a clear Ruby error without attempting API callbacks. Other job-json failures post `record_update_job_error` to the API before re-raising. Orchestrator treats absent-`mark_as_processed` exits as `system_failure` regardless.

### Image build

`Dockerfile.ecosystem` production stage:

```dockerfile
# Repository is copied into /home/dependabot/app during image build.
ENTRYPOINT ["/home/dependabot/app/kube/dependabot-entrypoint"]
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

Per-run env (DEPENDABOT*JOB_ID, DEPENDABOT_JOB_TOKEN, DEPENDABOT_API_URL, STANDALONE*\*) is injected dynamically into the generated compose-yml by `Container::Compose::Runner`.

`AppConfig.internal_api_url` defaults to `"http://localhost:3000/api/internal"` (host network). Configurable via `SETTINGS__INTERNAL_API_URL`.

Sanitization list (`Container::Compose::Runner#sanitized_compose_conf`) gains `DEPENDABOT_JOB_TOKEN`.

### Kubernetes

Pod template changes (operator-applied through `UpdaterConfig.updater_template_path`):

Operator-supplied pod templates configured through `UpdaterConfig.updater_template_path` must:

1. Drop `command: [bundle, exec, rake, ...]`. Image ENTRYPOINT runs the wrapper.
2. Set `args: ["%<command>s"]`.
3. Add DEPENDABOT\_\* env vars via `%<...>s` template substitution.
4. Ensure updater pod can reach web service (`http://<web-service>.<namespace>.svc.cluster.local:3000/api/internal`).

`Container::Kubernetes::Runner#template_args` provides `job_id`, `job_token`, `api_url`, `job_path`, and command values. `sanitized_updater_template` adds `DEPENDABOT_JOB_TOKEN`.

## Rollout plan

Big-bang refactor branch with old-code deletion before final validation. Phase commits are review checkpoints, not a feature-flag rollout; the branch is merged only after the new upstream flow and grouped-update refresh behavior pass validation.

### Phase 1 — Internal API skeleton

- DB migrations: `update_runs` new columns; `update_jobs.dependencies`; `update_warnings` table; grouped MR metadata columns on `merge_requests`; AR encryption setup.
- `Update::Run` / `Update::Job` / `Update::Warning` model changes.
- Minimal standalone-only `Updater::RunStore` implementation.
- `Internal::API` mount with all endpoints stubbed (204 responses, no business logic).
- `JobTokenAuth` concern.
- Unit specs for everything in isolation.

App unchanged in behavior.

### Phase 2 — Job.json generation in container

- `Updater::JobJsonBuilder` service.
- `Dependabot::Updater::JobJsonTask`, `BuilderContext::ServiceContext`, `BuilderContext::StandaloneContext`.
- `dependabot:build_job_json` rake task.
- `Github::Vulnerabilities::LocalStore` cache backend change.
- Wrapper script `kube/dependabot-entrypoint`.
- `Dockerfile.ecosystem` ENTRYPOINT change.
- Specs covering full upstream schema mapping, including `dependency-groups`, `existing-group-pull-requests`, and `dependency-group-to-refresh`.

App still unchanged — wrapper exists but isn't reachable through current rake-task flow.

### Phase 3 — New MR pipeline

- `Gitlab::MergeRequest::CreateFromChange`, `UpdateFromChange`, `Close`.
- All `Updater::Callbacks::*` services.
- Wire callbacks into API endpoint handlers.
- Per-feature parity checklist drawn from auditing current `Dependabot::MergeRequest::CreateService` and `Gitlab::MergeRequest::Creator`: assignees, reviewers, approvers, CODEOWNERS users/groups, custom labels, language labels, vulnerability severity labels, milestones, commit-message options/trailers, author details, branch naming options, command footer, fork target project, auto-merge candidate metadata, merge-train/delay handling, auto-approve skip-if-already-approved, unsubscribe, superseded-MR cleanup, persisted MR metadata (`auto_merge`, `squash`, `config_name`, vulnerabilities), dry-run handling, closed-MR skip, and resilient create error handling when GitLab creates the MR but later metadata calls fail.
- Specs against fixture upstream payloads, including grouped create, grouped refresh update, and grouped close reasons.

App still unchanged — new MR pipeline reachable only via internal API, which has no producer yet.

### Phase 4 — Container orchestrator rewrite

- `Container::Orchestrator` new signature.
- `Container::Compose::Runner` and `Kubernetes::Runner` changes.
- docker-compose.yml + Kubernetes template placeholder contract updates.
- Specs covering env-var construction.

After Phase 4 the container env contract is ready for the unconditional job rewrite. No runtime flow-selection flag is introduced.

### Phase 5 — Cutover

- `UpdateRunnerJob`, MR recreate paths, and standalone rake tasks rewritten to use new flow unconditionally.
- Grouped MR refresh arguments added (`dependency_names`, `dependency_group_to_refresh`) and open grouped MR refreshes scheduled explicitly by `DynamicJobSchedulerJob` alongside the normal update job.
- `PostUpdateHooksJob` introduced.
- Standalone-mode bits: single-run `Updater::RunStore`, internal-API-only route setup, standalone rake task rewrite.
- Standalone-mode integration specs against the normal standalone server/internal API contract.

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
- Manual smoke against fixture GitLab project: ungrouped MR creation, grouped MR creation, grouped MR refresh, update PR, close PR, error, warning, container crash.
- Real nuget grouped update to validate optional `dependency-group` update payloads and the cross-language wrapper.

## Risks and mitigations

| Risk                                                                | Mitigation                                                                                                                                                                                                                                        |
| ------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| MR pipeline feature regression (deepest GitLab integration surface) | Per-feature checklist in Phase 3; spec each against fixture payload; manual smoke with assignees/reviewers/labels/milestones/approvers in Phase 7.                                                                                                |
| Grouped update refresh skipped by upstream                          | Persist group identity and dependency sets. Emit `existing-group-pull-requests` for scheduled creation jobs and have `DynamicJobSchedulerJob` enqueue explicit grouped refresh jobs with `dependency-group-to-refresh` for every open grouped MR. |
| Grouped MR branch collisions when target versions change            | Implement upstream digest behavior for group branches using sorted dependency name/version/removed data. Specs prove changed target versions create a different branch.                                                                           |
| Long-lived branch drift                                             | Weekly rebase. Phase boundaries are natural rebase points.                                                                                                                                                                                        |
| Operators with custom k8s pod templates                             | Documented env-var additions in CHANGELOG with diff against reference template. Migration script provided.                                                                                                                                        |
| Operators with docker-compose overrides                             | Documented env-var additions. Mechanical merge.                                                                                                                                                                                                   |
| Standalone-mode users scripting rake tasks                          | Public rake CLI surface (`dependabot:update[...]`) preserved. Internal change only. CHANGELOG entry.                                                                                                                                              |
| Existing `Update::Run` rows                                         | New columns have defaults. Old rows display correctly with nil/empty new fields.                                                                                                                                                                  |
| GitHub Advisory cache staleness                                     | `Rails.cache` with 1h TTL is better than today's per-process `RequestStore` window. SolidCache shared across containers in service mode.                                                                                                          |
| Internal API exposure if `web` publicly accessible                  | Bearer-token before filter. Tokens per-run, encrypted at rest, cleared on finalize. Defense in depth: document firewalling `/api/internal` via ingress.                                                                                           |
| Updater container DB access (service mode)                          | Already required by current `ServiceMode::Runner` for project/config lookup. No new requirement.                                                                                                                                                  |
| Image entrypoint change breaks debug `docker run` invocations       | `--entrypoint=""` standard escape hatch documented.                                                                                                                                                                                               |
| Rake task failure visibility                                        | `JobJsonTask` posts `record_update_job_error` itself before re-raising. Orchestrator safety net handles cases where even error reporting fails.                                                                                                   |
| Container start-up latency from bundle exec rake                    | Bootsnap precompiled (`Dockerfile.ecosystem` line 60). Cold start ~2-3s. Acceptable.                                                                                                                                                              |

## Documentation deliverables

- `CHANGELOG.md`: architecture change, env-var additions, k8s pod template diff.
- `docs/config/environment.md`: new `SETTINGS__INTERNAL_API_URL`.
- Kubernetes operators: update configured `UpdaterConfig.updater_template_path` templates to the new ENTRYPOINT/args/env contract.

## References

- Job JSON contract: captured by `spec/services/updater/job_json_builder_spec.rb`.
- Callback payload contract: captured by `spec/api/internal/update_jobs_spec.rb` and callback fixtures/specs.
- Container command contract: captured by container runner specs and environment variable assertions.
