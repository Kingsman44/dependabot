# Current Updater Flow

This page maps how the current upstream-compatible dependency update architecture runs updates and applies
GitLab-specific merge request behavior. It replaces the legacy in-process `dependabot-core` orchestration with the
upstream updater container flow: Rails creates a run, the updater image executes `bin/run update_files`, and upstream
callbacks drive all durable results through the internal API.

Compared with [Legacy Updater Flow](legacy-updater-flow.md), Rails no longer fetches files, parses dependencies, runs
package-manager checkers, or updates dependency files itself. Those steps now happen inside the ecosystem updater image
using upstream `dependabot-core` commands and job-json shape.

## Implementation Layers

| Layer                        | Main components                                                                                                                                                 | Purpose                                                                                                                                       |
| ---------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Triggering                   | `DynamicJobSchedulerJob`, `UpdateRunnerJob`, `Mr::UpdateJob`, `Mr::RecreateJob`, rake tasks                                                                     | Start scheduled, targeted refresh, standalone, and MR recreation runs.                                                                        |
| Run identity and persistence | `Updater::RunStore`, `Updater::ServiceMode::RunStore`, `Updater::JobTokenIssuer`, `Update::Run`                                                                 | Create runs, persist run-scoped callback tokens, verify callbacks, store failures, warnings, metadata, dependency files, and final status.    |
| Container orchestration      | `Container::Orchestrator`, `Container::Compose::Runner`, `Container::Kubernetes::Runner`, `Container::Rake::Runner`                                             | Launch the selected ecosystem updater with upstream environment variables and the `update_files` command.                                     |
| Job JSON bridge              | `kube/dependabot-entrypoint`, `dependabot:build_job_json`, `Dependabot::Updater::JobJsonTask`, `Dependabot::Updater::BuilderContext`, `Updater::JobJsonBuilder` | Build upstream-shaped `job.json` inside the updater container from Rails DB state or standalone env state.                                    |
| Upstream updater             | `bin/run update_files`, `FileFetcherCommand`, `UpdateFilesCommand`, `Dependabot::Updater::Operations::*`                                                        | Fetch dependency files, build dependency snapshot, select update operation, create/update/close dependency pull requests, and emit callbacks. |
| Internal callback API        | `Internal::API`, `Internal::UpdateJobs`, `Internal::Concerns::JobTokenAuth`, `Updater::Callbacks::*`                                                            | Receive upstream callbacks, authenticate them with per-run bearer token, and translate payloads into app persistence or GitLab actions.       |
| GitLab integration           | `Gitlab::MergeRequest::CreateFromChange`, `UpdateFromChange`, `Close`, `PullRequestContext`, `VulnerabilityContext`                                             | Create, update, close, approve, auto-merge, unsubscribe, label, and persist GitLab merge requests from upstream dependency-change payloads.   |
| Post-update hooks            | `PostUpdateHooksJob`, `Updater::PostUpdate::*`                                                                                                                  | Run GitLab-only cleanup/issue hooks after final callback. Current branch has service classes present but hook bodies are still TODO stubs.    |

## Scheduled Service-Mode Flow

Scheduled service-mode updates start in Rails, create a persisted `Update::Run`, mint a per-run token, then launch an
upstream updater container. The container calls back to the Rails internal API while it runs.

```text
DynamicJobSchedulerJob.perform(project_id = nil)
  |
  +--> schedulable Update::Job rows:
  |      enabled project + enabled job + next_run_at <= now
  |      ordered by next_run_at, locked with FOR UPDATE SKIP LOCKED
  |
  v
schedule_job(update_job)
  |
  +--> UpdateRunnerJob.perform_later(update_job.id)
  +--> Updater::GroupedRefreshScheduler.call(update_job: update_job)
  |      |
  |      +--> for each open grouped MR:
  |             UpdateRunnerJob.perform_later(
  |               update_job.id,
  |               dependency_names: mr.dependency_names,
  |               dependency_group_to_refresh: mr.dependency_group_name
  |             )
  |
  +--> update last_scheduled_at and next_run_at
```

`UpdateRunnerJob` owns the run lifecycle around the container call:

```text
UpdateRunnerJob.perform(update_job_id, dependency_names:, dependency_group_to_refresh:, security_updates_only:, ignore_rules:)
  |
  +--> good_job concurrency key: update_job:<id>
  +--> run_within_context(job: dep-update, project, ecosystem, directory)
  |
  v
run_update
  |
  +--> run_store = Updater::RunStore.current
  |      |
  |      +--> service mode: Updater::ServiceMode::RunStore persists through ActiveRecord
  |      +--> standalone: in-memory single-run store
  |
  +--> run_store.create_run!(
  |      update_job: update_job,
  |      dependency_names: dependency_names,
  |      dependency_group_to_refresh: dependency_group_to_refresh,
  |      ignore_rules: ignore_rules,
  |      security_updates_only: security_updates_only
  |    )
  |      |
  |      +--> creates Update::Run(status: running, started_at/created_at, run options)
  |
  +--> Updater::JobTokenIssuer.call(run_store:, run:)
  |      |
  |      +--> SecureRandom.urlsafe_base64(48)
  |      +--> persist encrypted Update::Run#job_token
  |
  v
Container::Orchestrator.call(
  run: run,
  project: update_job.project,
  package_ecosystem: update_job.package_ecosystem,
  directory: update_job.directory,
  config_name: update_job.name,
  command: "update_files"
)
```

`UpdateRunnerJob` blocks until the container backend returns. If the updater exits without a final
`mark_as_processed` callback, the job records a `system_failure` through `RunStore#fail_run!` and raises
`Container::Failure`.

## Container Orchestration Flow

`Container::Orchestrator` prepares the environment expected by upstream `dependabot-core` and dispatches to the
configured runner backend.

```text
Container::Orchestrator#call
  |
  +--> AppConfig.standalone?
  |      |
  |      +--> yes: Compose::Runner.call(...)
  |
  +--> UpdaterConfig.deploy_mode
         |
         +--> k8s     -> Container::Kubernetes::Runner.call(...)
         +--> compose -> Container::Compose::Runner.call(...)
         +--> test    -> Container::Rake::Runner.call(...)
```

Base arguments passed to every backend:

```text
project_name: project.name or standalone project_name
package_ecosystem: update_job.package_ecosystem
command: "update_files"
env_vars:
  DEPENDABOT_JOB_ID    = run.id
  DEPENDABOT_JOB_TOKEN = run.job_token
  DEPENDABOT_API_URL   = AppConfig.internal_api_url
  DEPENDABOT_JOB_PATH  = /tmp/dependabot/job.json
```

In service mode, `DEPENDABOT_API_URL` points at the configured Rails internal API URL. In standalone mode,
`AppConfig.internal_api_url` returns the currently running local callback server URL when present.

Standalone runs add job-json lookup variables:

```text
STANDALONE_PROJECT_NAME
STANDALONE_PACKAGE_ECOSYSTEM
STANDALONE_DIRECTORY
STANDALONE_CONFIG_NAME
```

When the credential proxy is enabled, the orchestrator also resolves project credentials and allowed registry secrets
for the current package ecosystem, directory, and config entry name. Compose and Kubernetes runners receive proxy
configuration; Compose also receives the list of secret env vars to strip from the updater container.

## Container Entrypoint And Job JSON Flow

The ecosystem image entrypoint runs repository-owned code first, writes upstream `job.json`, then hands off to the
upstream updater command.

```text
kube/dependabot-entrypoint
  |
  +--> bundle exec rake dependabot:build_job_json
  |
  +--> cd /home/dependabot/dependabot-updater
  |
  +--> exec bin/run "$@"       # normally: update_files
```

`dependabot:build_job_json` bridges application state to upstream shape:

```text
dependabot:build_job_json
  |
  v
Dependabot::Updater::JobJsonTask.call
  |
  +--> context = Dependabot::Updater::BuilderContext.from_env
  |      |
  |      +--> service mode:
  |      |      ServiceContext.new(run_id: DEPENDABOT_JOB_ID)
  |      |        - loads Update::Run.includes(job: [:project, :merge_requests])
  |      |        - resolves project.configuration.entry(name, package_ecosystem, directory)
  |      |        - fetches GitLab credentials with secrets
  |      |        - fetches vulnerability advisories from Github::Vulnerabilities::LocalStore
  |      |        - lists open existing ungrouped and grouped MergeRequest rows
  |      |
  |      +--> standalone mode:
  |             StandaloneContext from STANDALONE_* env vars
  |             - fetches project configuration from GitLab
  |             - has no existing persisted pull requests
  |
  +--> Updater::JobJsonBuilder.call(context: context)
  |
  +--> write JSON.pretty_generate({ job: ... }) to DEPENDABOT_JOB_PATH
```

If job-json creation fails, `JobJsonTask` posts `record_update_job_error(error_type: "job_json_creation_failed")`
through `Dependabot::Updater::ApiClient`, then re-raises so the container fails.

`Updater::JobJsonBuilder` maps application configuration to upstream job keys:

```text
config entry
  |
  +--> allowed-updates          from allow rules
  +--> ignore-conditions        from ignore rules, unless run.ignore_rules?
  +--> dependency-groups        from groups config
  +--> credentials              from GitLab credentials + allowed registries
  +--> package-manager          from internal package manager mapping
  +--> source                   GitLab repo/directory/directories/branch/API endpoint
  +--> security-advisories      from vulnerability local store
  +--> existing-pull-requests   from open ungrouped MergeRequest records
  +--> existing-group-pull-requests from open grouped MergeRequest records
  +--> dependencies             from targeted refresh dependency_names
  +--> dependency-group-to-refresh from grouped refresh or MR recreation
  +--> updating-a-pull-request  true when dependencies or group refresh are present
```

## Upstream `update_files` Flow

After `job.json` exists, the updater image runs upstream `dependabot-core`. Rails is no longer in the dependency
fetch/check/update loop; it observes results only through callbacks.

```text
bin/run update_files
  |
  v
bin/update_files.rb
  |
  +--> FileFetcherCommand#run
  |      |
  |      +--> read DEPENDABOT_JOB_PATH
  |      +--> build Dependabot::Job
  |      +--> clone/fetch repository contents
  |      +--> fetch dependency files
  |      +--> capture base_commit_sha
  |      +--> callback: record_ecosystem_versions
  |
  v
UpdateFilesCommand#run
  |
  +--> build update Dependabot::Job
  +--> DependencySnapshot.create_from_job_definition
  +--> callback: update_dependency_list
  +--> callback: record_ecosystem_meta / record_cooldown_meta during operation
  +--> Dependabot::Updater#run
  |      |
  |      +--> choose operation from job shape:
  |             - GroupUpdateAllVersions for normal version-update jobs
  |             - RefreshVersionUpdatePullRequest for targeted ungrouped refresh
  |             - RefreshGroupUpdatePullRequest for targeted grouped refresh
  |             - CreateSecurityUpdatePullRequest for security-only jobs
  |             - other upstream refresh/security operations as selected by core
  |
  +--> callback: mark_as_processed(base_commit_sha)
```

For normal version updates, upstream grouped-update behavior runs before ungrouped dependency updates:

```text
GroupUpdateAllVersions
  |
  +--> configured dependency groups exist?
  |      |
  |      +--> yes: attempt each group first
  |             |
  |             +--> existing-group-pull-requests contains group?
  |             |      |
  |             |      +--> yes: skip normal group creation for that group
  |             |
  |             +--> build one grouped DependencyChange
  |             +--> callback: create_pull_request with dependency-group payload
  |
  +--> run ungrouped dependency updates for remaining dependencies
         |
         +--> package-manager UpdateChecker
         +--> package-manager FileUpdater
         +--> build DependencyChange
         +--> callback: create_pull_request per dependency
```

Existing grouped MRs are refreshed by separate scheduler-created targeted jobs, not by the normal scheduled group
creation pass.

## Internal Callback API Flow

Every upstream callback targets `DEPENDABOT_API_URL/update_jobs/:job_id/<endpoint>` and includes
`Authorization: Bearer <DEPENDABOT_JOB_TOKEN>`.

```text
HTTP callback
  |
  v
Internal::API
  |
  +--> prefix: /api
  +--> namespace: /internal
  +--> mount Internal::UpdateJobs
  |
  v
Internal::Concerns::JobTokenAuth
  |
  +--> current_run = Updater::RunStore.current.find(params[:job_id])
  |      |
  |      +--> not found -> 404 Unknown job
  |
  +--> bearer_token = Authorization header
  +--> run_store.verify_token(current_run, bearer_token)
         |
         +--> false -> 401 Unauthorized
```

Authenticated callback routes:

| Endpoint                           | Method     | Handler                                       | Effect                                                                |
| ---------------------------------- | ---------- | --------------------------------------------- | --------------------------------------------------------------------- |
| `/create_pull_request`             | POST       | `Updater::Callbacks::CreatePullRequest`       | Create and persist a GitLab MR from an upstream dependency change.    |
| `/update_pull_request`             | POST/PATCH | `Updater::Callbacks::UpdatePullRequest`       | Update an existing GitLab MR from an upstream dependency change.      |
| `/close_pull_request`              | POST/PATCH | `Updater::Callbacks::ClosePullRequest`        | Close a matching GitLab MR and remove its branch.                     |
| `/record_update_job_error`         | POST       | `Updater::Callbacks::RecordError`             | Append an `Update::Failure`.                                          |
| `/record_update_job_unknown_error` | POST       | `Updater::Callbacks::RecordError`             | Append an unknown-error `Update::Failure`.                            |
| `/record_update_job_warning`       | POST       | `Updater::Callbacks::RecordWarning`           | Append an `Update::Warning`.                                          |
| `/record_ecosystem_versions`       | POST       | `Updater::Callbacks::RecordEcosystemVersions` | Store ecosystem version metadata on the run.                          |
| `/record_ecosystem_meta`           | POST       | `Updater::Callbacks::RecordEcosystemMeta`     | Store ecosystem metadata on the run.                                  |
| `/record_cooldown_meta`            | POST       | `Updater::Callbacks::RecordCooldownMeta`      | Store cooldown metadata on the run.                                   |
| `/update_dependency_list`          | POST       | `Updater::Callbacks::UpdateDependencyList`    | Store dependency file inventory on the update job.                    |
| `/increment_metric`                | POST       | `Updater::Callbacks::IncrementMetric`         | Route upstream metric callback to Yabeda.                             |
| `/mark_as_processed`               | PATCH      | `Updater::Callbacks::MarkAsProcessed`         | Finalize run, clear token, enqueue post-update hooks in service mode. |
| `/blocked_versions`                | GET        | inline handler                                | Return an empty blocked-versions set.                                 |
| `/create_dependency_submission`    | POST       | inline handler                                | Current branch returns `501 Not implemented`.                         |

Callback payloads are normalized from upstream kebab-case keys to application snake_case keys before services receive
them.

## Merge Request Callback Flow

Pull request callbacks convert upstream `DependencyChange` payloads into GitLab-specific operations.

```text
create_pull_request / update_pull_request / close_pull_request callback
  |
  v
Updater::Callbacks::*
  |
  +--> change = Gitlab::MergeRequest::Change.new(payload:, run:)
  |      |
  |      +--> dependencies
  |      +--> updated_dependency_files
  |      +--> base_commit_sha
  |      +--> commit_message, pr_title, pr_body
  |      +--> dependency_group_name from payload dependency_group.name or run.dependency_group_to_refresh
  |      +--> main_dependency = group name for grouped changes, first dependency for ungrouped changes
  |
  +--> config_entry from run.job.project.configuration
  |
  v
Gitlab::MergeRequest::*FromChange / Close
```

### New GitLab Merge Request

```text
Gitlab::MergeRequest::CreateFromChange.call(project:, config_entry:, change:, run:)
  |
  +--> dry run?
  |      |
  |      +--> yes: skip
  |
  +--> closed MR exists for generated source branch + target branch?
  |      |
  |      +--> yes: skip
  |
  v
Dependabot::PullRequestCreator
  |
  +--> source from project/config entry
  +--> base_commit from change.base_commit_sha
  +--> dependencies from change.dependencies
  +--> files from change.updated_dependency_files
  +--> credentials from project GitLab token
  +--> vulnerabilities_fixed from Gitlab::MergeRequest::VulnerabilityContext
  +--> commit message, PR title, PR body from upstream payload
  +--> assignees, reviewers, approvers, milestone, labels, fork options, squash/auto-merge options
  |
  v
gitlab_creator.create
  |
  +--> create MergeRequest record with:
  |      GitLab id/iid/web_url/project, job, package ecosystem, directory, config name,
  |      branch, target_branch, commit_message, dependency_file_dir,
  |      main_dependency, update_from, update_to,
  |      dependency_group_name, dependency_changes, vulnerabilities, auto_merge, squash
  |
  +--> add vulnerability severity labels when needed
  +--> approve MR when auto_approve is configured
  +--> accept MR / add to merge train when auto-merge rules allow
  +--> unsubscribe when configured
  +--> RunStore#record_pull_request(run, merge_request)
```

In service mode, `Gitlab::MergeRequest::ServiceMode::CreateFromChange` persists the `MergeRequest` row immediately and
checks locally persisted closed MRs before creating another MR for the same branch/target.

### Existing GitLab Merge Request Update

```text
Gitlab::MergeRequest::UpdateFromChange.call(project:, config_entry:, change:, run:)
  |
  +--> find open MergeRequest for run.job
  |      |
  |      +--> grouped change: dependency_group_name matches change.dependency_group_name
  |      +--> ungrouped change: main_dependency matches change.main_dependency
  |
  +--> Dependabot::PullRequestUpdater#update
  |      |
  |      +--> source from project/config entry
  |      +--> base_commit from change.base_commit_sha
  |      +--> old_commit from persisted merge_request.commit_message
  |      +--> pull_request_number = merge_request.iid
  |      +--> files from change.updated_dependency_files
  |      +--> provider_metadata target_project_id from persisted MR
  |
  +--> update MergeRequest#commit_message
  +--> update MergeRequest#dependency_changes when payload includes dependency list
  +--> RunStore#record_pull_request(run, merge_request)
```

### Existing GitLab Merge Request Close

```text
Gitlab::MergeRequest::Close.call(project:, change:, run:)
  |
  +--> find MergeRequest for run.job
  |      |
  |      +--> prefer opened MRs, fall back to any state
  |      +--> grouped change: dependency_group_name matches
  |      +--> dependency_names payload: sorted dependency_names match
  |      +--> otherwise: main_dependency matches
  |
  +--> already closed?
  |      |
  |      +--> yes: return persisted MR
  |
  +--> gitlab.update_merge_request(state_event: "close")
  +--> Gitlab::BranchRemover.call(project.name, merge_request.branch)
  +--> merge_request.close
```

## Targeted Refresh And MR Recreation Variants

Single-MR refreshes and MR recreation now enqueue the same upstream container flow with different run options. The old
`Dependabot::MergeRequest::RecreateService` path is gone.

```text
Mr::UpdateJob.perform(project_name, mr_iid, ecosystem_update:)
  |
  +--> skip when MR closed, assignee mismatch, or auto-rebase has no conflicts
  |
  +--> conflicts?
  |      |
  |      +--> no: gitlab.rebase_merge_request(project_name, mr_iid)
  |      |
  |      +--> yes: UpdateRunnerJob.perform_later(update_job.id, **refresh_args)
```

```text
Mr::RecreateJob.perform(project_name, mr_iid, discussion_id)
  |
  +--> reply to discussion that recreation is queued
  +--> UpdateRunnerJob.perform_later(update_job.id, **refresh_args)
  +--> reply success/failure to discussion when discussion_id is present
```

Refresh arguments:

```text
refresh_args
  |
  +--> dependency_names: mr.dependency_names
  +--> ignore_rules: true
  +--> dependency_group_to_refresh: mr.dependency_group_name when grouped MR
```

`JobJsonBuilder` turns these run options into upstream job fields:

```text
dependencies = dependency_names
dependency-group-to-refresh = dependency_group_to_refresh
updating-a-pull-request = true
existing-pull-requests / existing-group-pull-requests = currently open persisted MRs
```

Upstream then selects refresh operations such as `RefreshVersionUpdatePullRequest` or
`RefreshGroupUpdatePullRequest` instead of normal group/create operations.

## Security Update Variant

```text
UpdateRunnerJob.perform_later(update_job.id, security_updates_only: true)
  |
  +--> run.security_updates_only = true
  |
  v
JobJsonBuilder
  |
  +--> security-updates-only = true
  +--> security-advisories = Github::Vulnerabilities::LocalStore.call(package_ecosystem)
  |
  v
upstream update_files
  |
  +--> operation selected by core security-update rules
  +--> create/update callbacks include vulnerability-fixing dependency changes
  |
  v
Gitlab::MergeRequest::VulnerabilityContext
  |
  +--> finds active local vulnerability records for dependency names
  +--> computes vulnerabilities_fixed for PullRequestCreator
  +--> drives severity labels and auto-merge decision inputs
```

## Standalone Flow

Standalone mode uses the same updater container and callback API contract, but the callback API is an embedded local
Puma server and run persistence is in memory.

```text
standalone rake dependabot:update[project_name, package_ecosystem, directory, config_name]
  |
  +--> run_store = Updater::RunStore.new
  +--> context = Dependabot::Updater::BuilderContext::StandaloneContext.new(...)
  +--> run = run_store.create_run!(update_job: context.update_job)
  +--> Updater::JobTokenIssuer.call(run_store:, run:)
  +--> server = Updater::CallbackServer.start(run_store: run_store)
  |      |
  |      +--> Puma on 127.0.0.1:0
  |      +--> app = Updater::RunStore::Middleware.new(Internal::API, run_store)
  |      +--> Updater::CallbackServer.current_url = http://127.0.0.1:<port>/api/internal
  |
  v
Container::Orchestrator.call(
  run: run,
  project_name: project_name,
  package_ecosystem: package_ecosystem,
  directory: directory,
  config_name: config_name,
  command: "update_files"
)
  |
  +--> env includes DEPENDABOT_API_URL from CallbackServer.current_url
  +--> env includes STANDALONE_* fields for job-json context
  |
  v
same container entrypoint -> same upstream update_files -> same callbacks
  |
  +--> callbacks mutate the in-memory Update::Run object
  |
  v
on container exit
  |
  +--> exit(1) unless run.success?
  +--> rescue: run_store.fail_run!(run, error:) when not finished
  +--> ensure: server.stop
```

Standalone single-dependency updates use the same pattern, but create the in-memory run with
`dependency_names: [dependency_name]` and `ignore_rules` from the rake argument.

Current branch note: `MarkAsProcessed` enqueues `PostUpdateHooksJob` only in service mode. The design document planned
inline standalone post-hooks, but the current implementation does not run those hooks inline yet.

## Run Finalization And Failure Flow

Upstream is expected to send `mark_as_processed` exactly once after update operations complete.

```text
PATCH /api/internal/update_jobs/:job_id/mark_as_processed
  |
  v
Updater::Callbacks::MarkAsProcessed.call(run_store:, run:, payload:)
  |
  +--> run.finished_at present?
  |      |
  |      +--> yes: no-op
  |
  +--> final_status = run.failures.any? ? failed : success
  |
  +--> run_store.finalize_run!(
  |      run,
  |      base_commit_sha: payload.fetch("base_commit_sha"),
  |      status: final_status
  |    )
  |      |
  |      +--> persist base_commit_sha, status, finished_at
  |      +--> clear job_token so later callbacks are unauthorized
  |
  +--> PostUpdateHooksJob.perform_later(run.id) when service mode
```

Container-level failures are handled outside the callback flow:

```text
UpdateRunnerJob#run_update after Container::Orchestrator returns
  |
  +--> update_run.finished_at present?
  |      |
  |      +--> yes: return normally
  |
  +--> no final callback:
         |
         +--> run_store.fail_run!(run, error: Container::Failure("Updater exited without mark_as_processed"))
         |      |
         |      +--> record_failure(error_type: "container_crash", error_details: ...)
         |      +--> finalize_run!(status: system_failure, job_token: nil)
         |
         +--> raise Container::Failure
```

```text
UpdateRunnerJob#handle_failure(error)
  |
  +--> run absent or already finished?
  |      |
  |      +--> yes: re-raise original error without overwriting completed run
  |
  +--> run_store.fail_run!(run, error: error)
  +--> raise Container::Failure("Update job failed")
  |
  +--> ensure save_worker_logs
         |
         +--> UpdateLogs.fetch
         +--> filter container polling noise
         +--> update_run.save_log_entries!(logs)
```

Callback-reported failures do not crash the Rails job by themselves. They append `Update::Failure` rows; final status
becomes `failed` when `mark_as_processed` sees any failures.

## Post-Update Hook Flow

In service mode, finalization schedules `PostUpdateHooksJob` after the upstream callback contract is complete.

```text
PostUpdateHooksJob.perform(run_id)
  |
  +--> run = Update::Run.find(run_id)
  |
  +--> Updater::PostUpdate::VulnerabilityIssueCreation.call(run: run)
  +--> Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup.call(run: run)
  +--> Updater::PostUpdate::ObsoleteMrCleanup.call(run: run)
  |
  +--> each service failure is logged and does not block siblings
```

Current branch pending work:

```text
Updater::PostUpdate::VulnerabilityIssueCreation#call
  |
  +--> TODO: create GitLab vulnerability issues for vulnerabilities reported by updater callbacks

Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup#call
  |
  +--> TODO: close open vulnerability issues for packages no longer present in latest dependency list

Updater::PostUpdate::ObsoleteMrCleanup#call
  |
  +--> TODO: close stale open merge requests superseded by updater create/update/close callbacks
```

## Callback Ordering Invariants

| Callback                                                           | Expected order                                | Notes                                                                                |
| ------------------------------------------------------------------ | --------------------------------------------- | ------------------------------------------------------------------------------------ |
| `record_ecosystem_versions`                                        | After file fetch                              | Stores package-manager/runtime versions when upstream emits them.                    |
| `update_dependency_list`                                           | Before update operations                      | Persists dependency file inventory to `Update::Job#dependency_files`.                |
| `record_ecosystem_meta`                                            | During update operation                       | Stores ecosystem metadata on `Update::Run`.                                          |
| `record_cooldown_meta`                                             | During update operation when cooldown applies | Stores cooldown metadata on `Update::Run`.                                           |
| `create_pull_request`, `update_pull_request`, `close_pull_request` | Zero or more during operation                 | Apply GitLab MR side effects and associate affected local MR rows with the run.      |
| `record_update_job_error`, `record_update_job_warning`             | Zero or more, any time                        | Append failures/warnings. Failures affect final run status.                          |
| `increment_metric`                                                 | Zero or more, any time                        | Metrics only; does not affect run status.                                            |
| `mark_as_processed`                                                | Last, normally once                           | Finalizes status, stores base commit, clears token, and schedules post-update hooks. |

## Source Map

| Topic                                        | File                                                                     |
| -------------------------------------------- | ------------------------------------------------------------------------ |
| Scheduler                                    | `app/jobs/dynamic_job_scheduler_job.rb`                                  |
| Main update job                              | `app/jobs/update_runner_job.rb`                                          |
| MR webhook rebase/recreate decision          | `app/jobs/mr/update_job.rb`                                              |
| MR recreate command                          | `app/jobs/mr/recreate_job.rb`                                            |
| Grouped refresh scheduling                   | `app/services/updater/grouped_refresh_scheduler.rb`                      |
| Run store base                               | `app/services/updater/run_store.rb`                                      |
| Service-mode run store persistence           | `app/services/updater/service_mode/run_store.rb`                         |
| Job token minting                            | `app/services/updater/job_token_issuer.rb`                               |
| Container dispatch                           | `app/services/container/orchestrator.rb`                                 |
| Runner base                                  | `app/services/container/runner_base.rb`                                  |
| Compose execution                            | `app/services/container/compose/runner.rb`                               |
| Kubernetes execution                         | `app/services/container/kubernetes/runner.rb`                            |
| Test/local rake execution                    | `app/services/container/rake/runner.rb`                                  |
| Container entrypoint                         | `kube/dependabot-entrypoint`                                             |
| Rake tasks                                   | `lib/tasks/dependabot.rake`                                              |
| Job-json task                                | `lib/dependabot/updater/job_json_task.rb`                                |
| Job-json context selection                   | `lib/dependabot/updater/builder_context.rb`                              |
| Service job-json context                     | `lib/dependabot/updater/builder_context/service_context.rb`              |
| Standalone job-json context                  | `lib/dependabot/updater/builder_context/standalone_context.rb`           |
| Updater API client for early job-json errors | `lib/dependabot/updater/api_client.rb`                                   |
| Job-json builder                             | `app/services/updater/job_json_builder.rb`                               |
| Internal API root                            | `app/api/internal/api.rb`                                                |
| Callback API routes                          | `app/api/internal/update_jobs.rb`                                        |
| Callback token auth                          | `app/api/internal/concerns/job_token_auth.rb`                            |
| Payload normalization                        | `app/api/internal/helpers/payload_normalizer.rb`                         |
| Callback handlers                            | `app/services/updater/callbacks/*.rb`                                    |
| Dependency-change value object               | `app/value_objects/gitlab/merge_request/change.rb`                       |
| MR creation from upstream change             | `app/services/gitlab/merge_request/create_from_change.rb`                |
| Service-mode MR persistence override         | `app/services/gitlab/merge_request/service_mode/create_from_change.rb`   |
| MR update from upstream change               | `app/services/gitlab/merge_request/update_from_change.rb`                |
| MR close from upstream change                | `app/services/gitlab/merge_request/close.rb`                             |
| MR pull request context                      | `app/value_objects/gitlab/merge_request/pull_request_context.rb`         |
| MR vulnerability context                     | `app/value_objects/gitlab/merge_request/vulnerability_context.rb`        |
| Standalone callback server                   | `app/services/updater/callback_server.rb`                                |
| Post-update job                              | `app/jobs/post_update_hooks_job.rb`                                      |
| Post-update hook services                    | `app/services/updater/post_update/*.rb`                                  |
| Upstream behavior reference                  | `docs/diagrams/upstream-updater-instrumentation.md`                      |
| Legacy behavior reference                    | `docs/diagrams/legacy-updater-flow.md`                                   |
| Architecture design                          | `docs/development/2026-05-27-upstream-compatible-architecture-design.md` |
