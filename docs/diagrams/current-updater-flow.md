# Current Updater Flow

This page maps how the current application runs dependency updates and applies GitLab-specific merge request behavior.
Unlike the upstream updater flow, this repository orchestrates Dependabot library components itself, then calls GitLab
through local service objects.

## Implementation Layers

| Layer | Main components | Purpose |
|---|---|---|
| Triggering | `UpdateRunnerJob`, rake tasks, `Job::Triggers::*` | Start scheduled, standalone, ad hoc, and MR-recreate update runs. |
| Container orchestration | `Container::Orchestrator`, `Container::Compose::Runner`, `Container::Rake::Runner` | Run update tasks inside ecosystem-specific updater environments. |
| Dependabot adapter | `Dependabot::Update::Runner`, `Files::*`, `Update::Checker` | Fetch files, parse dependencies, evaluate rules, check versions, update files. |
| GitLab integration | `Dependabot::MergeRequest::CreateService`, `Gitlab::MergeRequest::Creator` | Create, update, rebase, approve, auto-merge, and persist GitLab merge requests. |
| Run persistence | `Update::Run`, `Update::Failure`, `Update::LogEntry`, `MergeRequest` | Store run status, errors, logs, and MR associations. |

## Scheduled Service-Mode Flow

Scheduled updates start in Rails, create an `Update::Run`, then launch an updater container. The container re-enters the
application through a rake task and executes one configured update job.

```text
Scheduler / API / JobsController
  |
  v
UpdateRunnerJob.perform(update_job_id)
  |
  +--> good_job concurrency key: update_job:<id>
  +--> create Update::Run(status: running)
  +--> run_within_context(job: dep-update, project, ecosystem, directory)
  |
  v
Container::Orchestrator.call(..., task_name: "update", task_args: [update_run.id])
  |
  +--> fetch project configuration for credential proxy context
  +--> collect allowed registry credentials when proxy enabled
  |
  v
Container::Compose::Runner
  |
  +--> build updater service from compose template
  +--> choose ecosystem image from updater_image_pattern
  +--> inject Rails/updater environment
  +--> run: docker compose run updater bundle exec rake dependabot:update[run_id]
  +--> teardown compose project when configured
```

Inside the updater container, `dependabot:update[run_id]` resolves the persisted run and prepends service-mode behavior:

```text
dependabot:update[run_id]
  |
  v
Job::Triggers::DependencyUpdate.call(run_id)
  |
  +--> ServiceMode::DependencyUpdate#call
  |      |
  |      +--> load Update::Run.includes(job: :project)
  |      +--> resolve config entry from project.configuration
  |      +--> run_update(config_entry, run_id)
  |      +--> validate_errors!
  |      +--> ensure save_execution_details
  |
  v
Dependabot::Update::Runner.call(project_name:, config_entry:, run_id:)
```

## Standalone And Ad Hoc Variants

Standalone mode can either execute directly when the current component is `updater`, or shell out to the same container
orchestrator used by service mode.

```text
standalone rake dependabot:update[project, ecosystem, directory, config_name]
  |
  +--> app component == updater?
  |      |
  |      +--> yes: Job::Triggers::DependencyUpdate.call(project, ecosystem, directory, config_name)
  |      +--> no: Container::Orchestrator.call(task_name: "update", task_args: [...])
```

Single-dependency updates use the same core runner, with dependency filtering and optional rule bypass:

```text
dependabot:update_single_dependency[dependency, project, ecosystem, directory, force_recreate, ignore_rules]
  |
  v
Job::Triggers::SingleDependencyUpdate
  |
  +--> find matching configuration entries
  +--> for each config entry:
         |
         +--> Dependabot::Update::Runner.call(
               dependency_name: dependency,
               force_recreate: force_recreate,
               ignore_rules: ignore_rules
             )
```

Merge request recreation is command-driven and updates an existing GitLab MR rather than creating a new one:

```text
dependabot:recreate_mr[project, mr_iid, discussion_id]
  |
  v
Job::Triggers::MergeRequestRecreate
  |
  v
Dependabot::MergeRequest::RecreateService
  |
  +--> load persisted MergeRequest
  +--> fetch files and parse only the MR's main dependency
  +--> run Update::Checker with ignore rules bypassed
  +--> verify target version still matches existing MR
  +--> Dependabot::PullRequestUpdater#update
  +--> optionally reply to and resolve the GitLab discussion
```

## Runner Setup

`Dependabot::Update::Runner` is the current implementation's main dependency-update entrypoint. It extends
`Dependabot::Update::Base`, which prepares Dependabot runtime state and shared helpers.

```text
Dependabot::Update::Base.call(run_id:, project_name:, ...)
  |
  +--> RequestStore[:update_run_id] = run_id
  +--> ENV["DEPENDABOT_JOB_ID"] = run_id or random UUID
  +--> ENV["DEPENDABOT_REPO_CONTENTS_PATH"] = tmp/repo-contents/<project>
  +--> RequestStore[:repo_contents_path] = same path
  +--> enable beta ecosystems experiment
  |
  v
Dependabot::Update::Runner#call
  |
  +--> fetch_gitlab_project
  +--> fetch_vulnerabilities when config entry is security-only
  +--> update
  +--> ensure local repo contents are removed
  |
  v
ensure Base.reset_environment!
```

In service mode, `Dependabot::Update::ServiceMode::Runner` is prepended through `ServiceModeConcern`:

```text
ServiceMode::Runner#call
  |
  +--> init_gitlab(project)
  +--> sync persisted configuration when app is not integrated
  +--> persist_dependency_files from fetched files onto Update::Job
  +--> super -> Dependabot::Update::Runner#call
```

## File Fetch And Parse Flow

```text
Dependabot::Update::Base#fetcher
  |
  +--> create_job_json
  |      |
  |      +--> JobJsonCreator.call(project_name, default_branch, config_entry)
  |      +--> ENV["DEPENDABOT_JOB_PATH"] = generated job file path
  |
  v
Dependabot::Files::Fetcher.call
  |
  +--> build Dependabot::SourceWrapper(repo, branch, directory/directories)
  +--> build Dependabot::Config::UpdateConfig(exclude_paths)
  +--> package-manager FileFetcher
  |
  +--> plain directory?
  |      |
  |      +--> clone repo contents
  |      +--> fetch files for one directory
  |      +--> return MultiDirFileFetcher(source, commit, [files])
  |
  +--> glob directory?
         |
         +--> clone repo contents
         +--> expand matching directories under repo path
         +--> fetch files for every matching directory
         +--> return MultiDirFileFetcher(source, commit, files_by_directory)
```

```text
Dependabot::Update::Base#directories
  |
  v
Dependabot::Files::Parser.call(multi_dir_file_fetcher:, config_entry:, credentials:)
  |
  +--> for each directory's dependency files
  |      |
  |      +--> package-manager FileParser
  |      +--> parse dependencies
  |      +--> filter by dependency_name for single-dependency/MR-recreate runs
  |
  v
[
  { name: directory, files: dependency_files, dependencies: parsed_dependencies },
  ...
]
```

## Dependency Processing Flow

The current runner iterates dependencies one at a time. It does not execute upstream-style grouped update operations in
the active update path.

```text
Dependabot::Update::Runner#update
  |
  +--> if single dependency requested and all parsed directories are empty:
  |      |
  |      +--> raise Dependabot::DependencyNotFound
  |
  v
for each parsed directory
  |
  +--> store actual directory in execution context when config directory was a glob
  |
  v
for each dependency
  |
  v
process_dependency(dependency, files, created_mrs)
  |
  +--> execution_context[:dependency] = dependency.name
  +--> updated_dependency = update_dependency(dependency, files)
  +--> result = create_dependency_update_mr(updated_dependency, created_mrs)
  |
  +--> result == updated-or-created?
  |      |
  |      +--> yes: skip post-update cleanup for this dependency
  |
  +--> no MR created/updated:
         |
         +--> VulnerabilityIssueCreation
         +--> ObsoleteVulnerabilityIssueCleanup
         +--> ObsoleteMrCleanup
```

## Update Checker Flow

`Dependabot::Update::Checker` wraps upstream package-manager checkers and converts the outcome into an
`UpdatedDependency` value object.

```text
Update::Checker.call(dependency, dependency_files, config_entry, credentials)
  |
  +--> ignore_rules disabled?
  |      |
  |      +--> RuleHandler.allowed?
  |             |
  |             +--> allow security updates when checker.vulnerable?
  |             +--> evaluate dependency-name and dependency-type allow rules
  |             +--> skipped if no rule allows dependency
  |
  +--> build package-manager UpdateChecker
  |      |
  |      +--> ignored_versions from ignore rules
  |      +--> security_advisories from local vulnerability store for security updates
  |      +--> requirements_update_strategy from versioning_strategy
  |      +--> update_cooldown from config entry
  |      +--> updater_options
  |
  +--> completely ignored?
  |      |
  |      +--> return UpdatedDependency(state: skipped)
  |
  +--> checker.up_to_date?
  |      |
  |      +--> return UpdatedDependency(state: up_to_date)
  |
  +--> requirements_to_unlock
  |      |
  |      +--> :none, :own, :all, or :update_not_possible
  |
  +--> update not possible?
  |      |
  |      +--> UpdateFailures.add(UpdateImpossible)
  |      +--> return UpdatedDependency(state: update_impossible)
  |
  v
checker.updated_dependencies(requirements_to_unlock)
  |
  v
Dependabot::Files::Updater.call
  |
  +--> package-manager FileUpdater#updated_dependency_files
  |
  v
UpdatedDependency(state: has_updates, updated_dependencies:, updated_files:, vulnerable:, vulnerabilities:)
```

If the checker raises, the error is captured and the method returns `UpdatedDependency(state: error, error:)`.

## Merge Request Creation And Update Flow

```text
create_dependency_update_mr(updated_dependency, created_mrs)
  |
  +--> updated_dependency.updates?
  |      |
  |      +--> no: return nil
  |
  +--> MR limit allows this type?
  |      |
  |      +--> no: log limit reached, return limit-reached
  |
  v
Dependabot::MergeRequest::CreateService.call(...)
  |
  +--> closed MR exists for target branch/source branch?
  |      |
  |      +--> yes: log and skip
  |
  +--> dry run?
  |      |
  |      +--> yes: log and skip
  |
  +--> create_mr || update_mr
  +--> approve_mr when configured and needed
  +--> accept_mr when auto-merge rules allow it
  +--> return GitLab MR
```

### New GitLab Merge Request

```text
Dependabot::MergeRequest::CreateService#create_mr
  |
  v
Gitlab::MergeRequest::Creator#call
  |
  +--> Dependabot::PullRequestCreator.new(...).gitlab_creator.create
  |      |
  |      +--> source: fetcher.source
  |      +--> base_commit: fetcher.commit
  |      +--> dependencies: updated_dependency.updated_dependencies
  |      +--> files: updated_dependency.updated_files
  |      +--> provider_metadata: target_project_id for fork updates
  |      +--> assignees, reviewers, approvers, milestone, labels, commit message options
  |      +--> vulnerability metadata and optional MR command footer
  |
  +--> persist_mr in service/integrated mode
  +--> add severity labels for vulnerable dependencies
  +--> close superseded MRs
  +--> return GitLab MR
```

Service-mode persistence adds local records and associations:

```text
ServiceMode::Creator#persist_mr
  |
  +--> create MergeRequest row with:
  |      |
  |      +--> GitLab id/iid/web_url/branch/target_branch
  |      +--> package_ecosystem, config_name, directory, dependency_file_dir
  |      +--> main_dependency, update_from, update_to
  |      +--> auto_merge, squash, target_project_id
  |      +--> fixed vulnerabilities
  |
  v
ServiceMode::CreateService#associate_with_update_run
  |
  +--> RequestStore[:update_run_id]
  +--> add MR to Update::Run#merge_requests
  +--> set MergeRequest#update_job_id
```

### Existing GitLab Merge Request

```text
Dependabot::MergeRequest::CreateService#update_mr
  |
  +--> update_mr? false?
  |      |
  |      +--> log skip reason:
  |            - rebase strategy none
  |            - on-failed-pipeline enabled but pipeline did not fail
  |            - auto rebase only and MR has no conflicts
  |            - MR already up to date
  |
  +--> recreate requested or MR has conflicts?
  |      |
  |      +--> yes: Dependabot::PullRequestUpdater#update with updated files
  |      +--> no: gitlab.rebase_merge_request
```

### Approval And Auto-Merge

```text
approve_mr
  |
  +--> skip unless auto_approve enabled and MR exists
  +--> skip when existing MR already approved by token user
  +--> gitlab.approve_merge_request
```

```text
accept_mr
  |
  +--> skip unless updated_dependency.auto_mergeable?
  +--> optional auto_merge.delay sleep
  +--> auto_merge.merge_train?
  |      |
  |      +--> yes: gitlab.add_merge_request_to_merge_train
  |      +--> no: gitlab.accept_merge_request(merge_when_pipeline_succeeds: true, squash: ...)
```

In service mode, `accept_mr` runs only outside integrated mode. Integrated mode defers auto-merge behavior to pipeline
and webhook handling.

## GitLab-Specific Post-Update Behavior

When no MR is created or updated for a dependency, runner-level cleanup operations execute:

```text
no update MR result
  |
  +--> Dependabot::Update::Operations::VulnerabilityIssueCreation
  +--> Dependabot::Update::Operations::ObsoleteVulnerabilityIssueCleanup
  +--> Dependabot::Update::Operations::ObsoleteMrCleanup
```

When a new MR is created, GitLab-specific MR work executes immediately:

```text
new GitLab MR created
  |
  +--> persist local MergeRequest record
  +--> link MR to current Update::Run and Update::Job
  +--> add vulnerability severity labels when dependency is vulnerable
  +--> close superseded MRs for same dependency/version context
  +--> optionally approve MR
  +--> optionally set auto-merge / merge train
```

## Run Finalization And Failure Flow

Service-mode update tasks always attempt to persist final execution details.

```text
ServiceMode::DependencyUpdate#call ensure save_execution_details
  |
  +--> failures = UpdateFailures.update_failures
  +--> impossible_updates = UpdateFailures.update_impossible_failures
  |
  +--> status:
  |      |
  |      +--> failed  when failures exist
  |      +--> warning when only impossible updates exist
  |      +--> success otherwise
  |
  +--> update_run.update!(finished_at:, status:)
  +--> update_run.save_errors!(failures)
  +--> update_run.save_log_entries!(UpdateLogs.fetch)
  +--> project.update!(last_update_run_at:, last_run_status:)
```

If the outer Rails job detects that the container failed before the run finalized, it marks the run as failed from the
worker side:

```text
UpdateRunnerJob#handle_failure(error)
  |
  +--> update_run.finished_at present?
  |      |
  |      +--> yes: re-raise original error without overwriting completed run
  |
  +--> capture_error(error)
  +--> update_run_details(status: failed, errors: UpdateFailures.update_failures, logs: [])
  +--> update_project_details(status: failed)
  +--> raise Container::Failure
```

Checker-level failures do not immediately raise out of the dependency loop. They are captured into the
`UpdatedDependency` state and/or `UpdateFailures`, allowing the run to finish and persist a complete summary.

## Current Grouping Note

Configuration entries can expose `groups`, and `Dependabot::Update::Base#dependency_groups` can build
`Dependabot::DependencyGroup` objects. The active current update path shown above still processes dependencies one at a
time through `Update::Checker` and `MergeRequest::CreateService`; it does not run upstream-style group operations that
compile multiple dependency updates into one grouped PR.

## Source Map

| Topic | File |
|---|---|
| Scheduled update job | `app/jobs/update_runner_job.rb` |
| Rake tasks and standalone branching | `lib/tasks/dependabot.rake` |
| Container dispatch | `app/services/container/orchestrator.rb` |
| Docker Compose updater execution | `app/services/container/compose/runner.rb` |
| Test/local rake execution | `app/services/container/rake/runner.rb` |
| Service-mode trigger/finalization | `app/services/job/triggers/service_mode/dependency_update.rb` |
| Standalone/container update trigger | `app/services/job/triggers/dependency_update.rb` |
| Single-dependency trigger | `app/services/job/triggers/single_dependency_update.rb` |
| MR recreate trigger | `app/services/job/triggers/merge_request_recreate.rb` |
| MR recreate implementation | `app/services/dependabot/merge_request/recreate_service.rb` |
| Dependabot runtime setup | `app/services/dependabot/update/base.rb` |
| Main dependency loop | `app/services/dependabot/update/runner.rb` |
| Service-mode runner additions | `app/services/dependabot/update/service_mode/runner.rb` |
| File fetching | `app/services/dependabot/files/fetcher.rb` |
| File parsing | `app/services/dependabot/files/parser.rb` |
| File updating | `app/services/dependabot/files/updater.rb` |
| Allow/ignore rule evaluation | `app/services/dependabot/update/rule_handler.rb` |
| Version checking and `UpdatedDependency` creation | `app/services/dependabot/update/checker.rb` |
| Updated dependency state/value object | `app/value_objects/dependabot/updated_dependency.rb` |
| MR create/update/rebase/approve/auto-merge | `app/services/dependabot/merge_request/create_service.rb` |
| GitLab MR creation details | `app/services/gitlab/merge_request/creator.rb` |
| Service-mode MR persistence | `app/services/gitlab/merge_request/service_mode/creator.rb` |
| Update-run/MR association | `app/services/dependabot/merge_request/service_mode/create_service.rb` |
| Run persistence helper | `app/helpers/update_run_helper.rb` |
| Run model | `app/models/update/run.rb` |
| Merge request model | `app/models/merge_request.rb` |
