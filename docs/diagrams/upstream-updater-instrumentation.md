# Upstream updater instrumentation

This page maps how upstream `dependabot-core` instruments `update_files` jobs. It covers regular single-dependency
version updates and grouped version updates. Source names in this document refer to upstream `dependabot-core` updater
components, not files vendored in this repository.

## Instrumentation layers

Upstream reports job progress through four layers:

| Layer | Mechanism | Purpose |
|---|---|---|
| Logs | `Dependabot.logger` | Human-readable job trace. |
| OpenTelemetry | `Dependabot::OpenTelemetry.tracer.in_span` | Internal spans around command and callback boundaries. |
| API callbacks | `Dependabot::Service` -> `Dependabot::ApiClient` | Durable job results: PRs, errors, warnings, dependency list, metadata, completion. |
| Metrics | `service.increment_metric` | Fire-and-forget counters for job start and unknown errors. |

## Entrypoint flow

```text
bin/run update_files
  |
  v
bin/update_files.rb
  |
  +--> FileFetcherCommand#run
  |      |
  |      +--> span: file_fetcher
  |      +--> read DEPENDABOT_JOB_PATH
  |      +--> build fetch Job
  |      +--> validate target branch
  |      +--> clone repo contents when configured
  |      +--> fetch dependency files
  |      +--> callback: record_ecosystem_versions when experiment enabled
  |      +--> expose FetchedFiles(base_commit_sha, dependency_files)
  |
  v
UpdateFilesCommand#run
  |
  +--> span: update_files
  +--> build update Job
  +--> optional callback: blocked_versions fetch when experiment enabled
  +--> DependencySnapshot.create_from_job_definition
  +--> callback: update_dependency_list
  +--> Dependabot::Updater#run
  +--> wait_for_calls_to_finish when threaded metadata enabled
  +--> callback: mark_as_processed(base_commit_sha)
```

## Operation selection

`Dependabot::Updater#run` chooses one operation class and records job start:

```text
Dependabot::Updater#run
  |
  +--> Operations.class_for(job)
  |      |
  |      +--> GroupUpdateAllVersions
  |      +--> RefreshGroupUpdatePullRequest
  |      +--> CreateSecurityUpdatePullRequest
  |      +--> RefreshSecurityUpdatePullRequest
  |      +--> RefreshVersionUpdatePullRequest
  |
  +--> callback: increment_metric("updater.started", operation: operation_class.tag_name)
  |
  v
operation_class.new(...).perform
```

For fresh version-update jobs, `GroupUpdateAllVersions` applies even when no dependency groups exist. If groups exist,
it processes grouped updates first, then delegates remaining ungrouped dependencies to `UpdateAllVersions`.

## Single dependency update

This flow is the ungrouped version-update path. It can be reached directly through `UpdateAllVersions` or via
`GroupUpdateAllVersions#run_ungrouped_dependency_updates` after grouped dependencies are marked as handled.

```text
UpdateAllVersions#perform
  |
  +--> log: Starting update job
  +--> notices = dependency_snapshot.notices
  +--> dependencies = dependency_snapshot.ungrouped_dependencies
  |
  v
for each dependency
  |
  v
check_and_create_pr_with_error_handling(dependency)
  |
  +--> update_checker_for(dependency)
  |      |
  |      +--> package-manager UpdateChecker
  |      +--> inputs: dependency files, ignored versions, security advisories, cooldown, experiments
  |
  +--> log: Checking if dependency needs updating
  +--> log: ignore conditions
  +--> log: Latest version is checker.latest_version
  |
  +--> all versions ignored?
  |      |
  |      +--> yes: log and stop dependency
  |
  +--> checker.up_to_date?
  |      |
  |      +--> yes: log No update needed and stop dependency
  |
  +--> PR already exists for latest version?
  |      |
  |      +--> yes: log existing PR and stop dependency
  |
  +--> requirements_to_unlock(checker)
  |      |
  |      +--> :none, :own, :all, or :update_not_possible
  |
  +--> update not possible?
  |      |
  |      +--> yes: log No update possible and stop dependency
  |
  +--> checker.updated_dependencies(requirements_to_unlock)
  |      |
  |      +--> one or more updated Dependency objects
  |
  +--> existing PR already matches updated dependencies?
  |      |
  |      +--> yes: log Pull request already exists and stop dependency
  |
  +--> peer dependency should update instead?
  |      |
  |      +--> yes: log and stop dependency
  |
  v
DependencyChangeBuilder.create_from(..., change_source: checker.dependency)
  |
  +--> package-manager FileUpdater
  +--> file_updater.updated_dependency_files
  +--> collect file_updater.notices
  +--> create DependencyChange(updated_dependencies, updated_dependency_files, notices)
  |
  v
record_warning_notices(notices)
  |
  +--> callback: record_update_job_warning for alertable warn notices
  |
  v
create_pull_request(dependency_change)
  |
  +--> log: Submitting dependency pull request for creation
  +--> callback: create_pull_request(dependency_change, base_commit_sha)
  +--> remember created PullRequest to avoid duplicates later in this job
  |
  v
ensure
  |
  +--> callback: record_ecosystem_meta(dependency_snapshot.ecosystem)
  +--> callback: record_cooldown_meta(job) when cooldown configured
```

### Single dependency callback shape

```text
Service#create_pull_request
  |
  v
ApiClient#create_pull_request
  |
  +--> span: create_pull_request
  +--> attributes: job_id, base_commit_sha, dependency_names
  +--> POST /update_jobs/:job_id/create_pull_request
       {
         "data": {
           "dependencies": [...],
           "updated-dependency-files": [...],
           "base-commit-sha": "...",
           "commit-message": "...",
           "pr-title": "...",
           "pr-body": "..."
         }
       }
```

Ungrouped changes omit `dependency-group`. Grouped changes add it.

## Grouped dependency update

This flow creates one pull request for a configured dependency group. The group is attempted before ungrouped
individual dependency updates.

```text
GroupUpdateAllVersions#perform
  |
  +--> dependency_snapshot.groups.any?
  |      |
  |      +--> yes: run_grouped_dependency_updates
  |
  +--> not multi-ecosystem update?
         |
         +--> yes: run_ungrouped_dependency_updates
```

```text
run_grouped_dependency_updates
  |
  +--> log: Starting grouped update job
  +--> log: Found N group(s)
  |
  +--> for each group
  |      |
  |      +--> existing group PR?
  |             |
  |             +--> yes: log existing PR, dependency_snapshot.mark_group_handled(group), skip creation
  |             +--> no: keep group for creation
  |
  v
for each group without existing PR
  |
  v
CreateGroupUpdatePullRequest#perform
  |
  +--> group empty?
  |      |
  |      +--> yes: warn and return nil
  |
  +--> log: Starting update group
  +--> dependency_change = compile_all_dependency_changes_for(group)
  |
  +--> dependency_change has updated dependencies?
  |      |
  |      +--> yes: callback: create_pull_request(grouped dependency_change, base_commit_sha)
  |      +--> no: log Nothing to update
  |
  +--> ensure around PR creation:
         |
         +--> callback: record_ecosystem_meta(dependency_snapshot.ecosystem)
         +--> callback: record_cooldown_meta(job) when cooldown configured
```

### Group compilation loop

`compile_all_dependency_changes_for(group)` incrementally updates dependency files. Each successful dependency update
feeds the next dependency's checker with the latest file state.

```text
compile_all_dependency_changes_for(group)
  |
  +--> prepare_workspace when repo clone path exists
  +--> group_changes = DependencyGroupChangeBatch(initial_dependency_files)
  +--> original_dependencies = dependency_snapshot.dependencies
  +--> notices = dependency_snapshot.notices
  |
  v
for each dependency in group.dependencies
  |
  +--> skip_dependency?(dependency, group)
  |      |
  |      +--> skip when dependency belongs to different directory
  |      +--> skip when already handled by previous group unless refreshing same group
  |
  +--> dependency_files = group_changes.current_dependency_files(job)
  +--> reparse dependency_files
  +--> dependency missing after reparse?
  |      |
  |      +--> yes: skip; previous dependency may have removed it
  |
  +--> dependency already changed by previous update?
  |      |
  |      +--> yes: add deduced updated dependency to group_changes and continue
  |
  v
compile_updates_for(dependency, dependency_files, group)
  |
  +--> update_checker_for(dependency, dependency_files, group)
  +--> log: Checking if dependency needs updating
  +--> all versions ignored?
  |      |
  |      +--> yes: maybe record security ignored, mark handled for group-by-name, return []
  |
  +--> semver rules allow grouping?
  |      |
  |      +--> no: mark handled for group-by-name, return []
  |
  +--> dependency_snapshot.add_handled_dependencies(dependency.name)
  +--> checker.up_to_date?
  |      |
  |      +--> yes: maybe record security update not found, return []
  |
  +--> requirements_to_unlock(checker)
  +--> update not possible?
  |      |
  |      +--> yes: maybe record security update error, return []
  |
  +--> checker.updated_dependencies(requirements_to_unlock)
  |
  v
create_change_for(lead_dependency, updated_dependencies, dependency_files, group)
  |
  +--> DependencyChangeBuilder.create_from(..., change_source: group)
  +--> package-manager FileUpdater updates current dependency files
  +--> returns per-dependency DependencyChange
  |
  v
group_changes.merge(dependency_change)
  |
  +--> updated dependencies accumulate
  +--> updated dependency files become input for next dependency
  +--> store workspace change when clone path exists
```

After the loop, grouped update creates one aggregate `DependencyChange`:

```text
DependencyChange.new(
  updated_dependencies: group_changes.updated_dependencies,
  updated_dependency_files: group_changes.updated_dependency_files,
  dependency_group: group,
  notices: notices
)
  |
  +--> all updated dependencies have previous versions?
  |      |
  |      +--> no: log and return nil
  |
  +--> record_warning_notices(notices)
  |      |
  |      +--> callback: record_update_job_warning for alertable warn notices
  |
  v
return aggregate DependencyChange
```

### Grouped callback shape

Grouped PR creation uses the same `create_pull_request` callback as individual updates, with group metadata included:

```text
Service#create_pull_request
  |
  v
ApiClient#create_pull_request
  |
  +--> span: create_pull_request
  +--> attributes: job_id, base_commit_sha, dependency_names
  +--> POST /update_jobs/:job_id/create_pull_request
       {
         "data": {
           "dependencies": [...],
           "updated-dependency-files": [...],
           "base-commit-sha": "...",
           "dependency-group": {
             "name": "...",
             "rules": {...}
           },
           "commit-message": "...",
           "pr-title": "...",
           "pr-body": "..."
         }
       }
```

## Error and completion flow

```text
FileFetcherCommand error
  |
  +--> callback: record_update_job_error(fetcher error type/details)
  +--> maybe capture exception
  +--> callback: mark_as_processed(base_commit_sha or "unknown")
  +--> stop before UpdateFilesCommand
```

```text
DependencySnapshot parse error
  |
  +--> callback: record_update_job_error(parser or update_files error type/details)
  +--> maybe callback: record_update_job_unknown_error when experiment enabled
  +--> callback: mark_as_processed(base_commit_sha)
  +--> stop before Updater#run
```

```text
Single dependency error inside UpdateAllVersions
  |
  +--> ErrorHandler#handle_dependency_error
  +--> callback: record_update_job_error(error_type, error_details)
  +--> maybe callback: record_update_job_unknown_error when experiment enabled
  +--> maybe callback: increment_metric("updater.update_job_unknown_error")
  +--> log dependency error
  +--> continue with next dependency unless run-halting error
```

```text
Grouped dependency error inside compile_updates_for/create_change_for
  |
  +--> dependency_snapshot.add_handled_dependencies(dependency.name)
  +--> ErrorHandler#handle_dependency_error
  +--> callback: record_update_job_error(error_type, error_details)
  +--> maybe callback: record_update_job_unknown_error when experiment enabled
  +--> maybe callback: increment_metric("updater.update_job_unknown_error")
  +--> return [] or false
  +--> continue group loop unless run-halting error
```

```text
Run-halting error
  |
  +--> raised back to Updater#run
  +--> callback: record_update_job_error(run-halting error type)
  +--> operation stops
  +--> UpdateFilesCommand still calls mark_as_processed after Updater#run returns
```

```text
Normal completion
  |
  +--> UpdateFilesCommand waits for threaded metadata callbacks when enabled
  +--> callback: mark_as_processed(base_commit_sha)
  +--> OpenTelemetry.shutdown
  +--> log Service summary when PRs or errors exist
```

## Callback summary

| Callback | Emitted from | Notes |
|---|---|---|
| `record_ecosystem_versions` | `FileFetcherCommand#post_ecosystem_versions` | Only when `record_ecosystem_versions` experiment is enabled and fetcher returns versions. |
| `update_dependency_list` | `Service#update_dependency_list` | Once after `DependencySnapshot` is built. |
| `increment_metric("updater.started")` | `Updater#run` | Tags include selected operation. |
| `create_pull_request` | `Service#create_pull_request` | Used by both single and grouped updates. Grouped payload includes `dependency-group`. |
| `update_pull_request` | refresh operations | Not part of fresh single/group creation, but same API client instrumentation. |
| `close_pull_request` | file-fetch and refresh paths | Used when dependency files disappear or existing PRs should close. |
| `record_update_job_error` | `ErrorHandler`, command parse/fetch handling, run-halting handling | Durable error event. |
| `record_update_job_unknown_error` | `ErrorHandler`, `BaseCommand`, parse/fetch handlers | Experiment-gated for unknown errors. |
| `record_update_job_warning` | `PullRequestHelpers#record_warning_notices` | Only alertable warning notices are sent. |
| `record_ecosystem_meta` | `UpdateAllVersions` and `CreateGroupUpdatePullRequest` ensure blocks | Skips nil ecosystem. |
| `record_cooldown_meta` | `UpdateAllVersions` and `CreateGroupUpdatePullRequest` ensure blocks | Skips jobs without cooldown. |
| `blocked_versions` | `UpdateFilesCommand#job` | GET request when `blocked_versions` experiment is enabled. |
| `mark_as_processed` | `UpdateFilesCommand#perform_job`, fetch/parse error exits, `BaseCommand#run` rescue | Final callback for processed jobs. |

## Upstream source map

These references use the upstream `dependabot-core` updater layout. They are included as lookup hints for readers who
are cross-checking this flow against upstream source code.

| Topic | Upstream file |
|---|---|
| Shell entrypoint | `bin/run` |
| Update command entrypoint | `bin/update_files.rb` |
| Command lifecycle and top-level error handling | `lib/dependabot/base_command.rb` |
| Repository/file fetching and ecosystem versions | `lib/dependabot/file_fetcher_command.rb` |
| Dependency snapshot, dependency list, updater invocation, completion | `lib/dependabot/update_files_command.rb` |
| Service callback adapter | `lib/dependabot/service.rb` |
| HTTP callback client and OpenTelemetry spans | `lib/dependabot/api_client.rb` |
| Updater operation selection and `updater.started` metric | `lib/dependabot/updater.rb`, `lib/dependabot/updater/operations.rb` |
| Single dependency update flow | `lib/dependabot/updater/operations/update_all_versions.rb` |
| Group operation coordinator | `lib/dependabot/updater/operations/group_update_all_versions.rb` |
| Group PR creation | `lib/dependabot/updater/operations/create_group_update_pull_request.rb` |
| Group update compilation loop | `lib/dependabot/updater/group_update_creation.rb` |
| File update to `DependencyChange` conversion | `lib/dependabot/dependency_change_builder.rb` |
| Dependency snapshot grouping and handled dependencies | `lib/dependabot/dependency_snapshot.rb` |
| Error reporting | `lib/dependabot/updater/error_handler.rb` |
| Warning notice reporting | `lib/dependabot/updater/security_update_helpers.rb` |
