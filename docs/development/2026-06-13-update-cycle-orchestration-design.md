# Update Cycle Orchestration Design

**Status:** Draft
**Date:** 2026-06-13
**Scope:** Restore full scheduled update behavior on top of the upstream-compatible updater architecture.

## Goal

The upstream-compatible architecture made each updater container execution map to one upstream `job.json` operation. That is correct for dependabot-core, but it removed one behavior the old app architecture provided: one scheduled update could perform all maintenance for a configured ecosystem and directory.

This design adds a GoodJob-batched orchestration layer that treats a scheduled update as one logical update cycle. GoodJob phase batches control execution order, while `Update::Run` records capture each physical updater execution. The UI shows run records with a new `name` column that identifies what each run did.

The logical update cycle must support:

1. Existing merge request refresh runs for MRs that existed before the cycle started.
2. A standard full dependency update run based on configured `allow`, `ignore`, groups, cooldown, and versioning rules.
3. One security backfill run that targets vulnerable dependencies the main version update run will not pick up because of normal `allow` rules.

## Problem

Upstream `job.json` fields select one operation class inside dependabot-core:

| Intent | Key fields | Upstream behavior |
| --- | --- | --- |
| Existing PR refresh | `dependencies`, `updating-a-pull-request: true` | Refresh one existing dependency or group PR. |
| Full version update | `security-updates-only: false`, no `dependencies` | Iterate allowed dependencies and create new PRs. Existing PRs are duplicate-suppression metadata. |
| Security create path | `security-updates-only: true`, exactly one dependency | Creates a security PR for the named vulnerable dependency. |
| Batched security path | `security-updates-only: true`, security groups or multiple dependencies | Uses grouped/all-version machinery. The app must pre-filter targets to vulnerable dependencies not covered by the main run. |

The app cannot express "refresh existing MRs, then full update, then backfill vulnerable dependencies missed by main rules" as one upstream job without changing upstream semantics. Trying to overload one job creates bugs:

- `existing-pull-requests` does not refresh MRs; it tells upstream not to create duplicate PRs.
- `security-updates-only: true` without `dependencies` does not scan every dependency for vulnerabilities.
- Passing every indirect dependency as `dependencies` is not safe. With multiple dependencies, upstream routes to grouped/all-version logic, so non-vulnerable but outdated dependencies can be updated unless the app first filters the list to vulnerable dependencies that the main run will not cover.
- Running existing MR refresh after the full update is wrong because it can refresh MRs that were created by the full update moments earlier.

## Architecture Decision

Use GoodJob batches as the operational cycle and phase representation.

- `Update::Run` remains the persisted execution history record.
- `GoodJob::Batch` is the operational cycle/phase object for ordering and callbacks.
- Add `Update::Run#name` so the UI can display why a run exists.
- Each cycle item has a scheduler service that enqueues `UpdateRunnerJob` inside a GoodJob phase batch.
- `UpdateRunnerJob` remains responsible for creating the `Update::Run` record and starting the updater container.

This gives explicit phase ordering through batch callbacks and keeps each physical run understandable in run history.

## Data Model

### `Update::Run`

Add two columns:

```ruby
add_column :update_runs, :name, :string, null: false, default: "version_update"
add_column :update_runs, :updating_pull_request, :boolean, null: false, default: false
```

Suggested names:

- `merge_request_refresh`
- `grouped_merge_request_refresh`
- `version_update`
- `security_backfill`

`name` is display metadata for UI, logs, metrics, and post-run hooks. Upstream job JSON behavior comes from explicit behavioral fields.

`updating_pull_request` is an explicit upstream behavior flag. It avoids using `name` to distinguish existing MR
refresh from security backfill, because both can have `dependency_names` and `security_updates_only: true`.

Existing run columns already store other targeting data:

- `dependency_names`
- `dependency_group_to_refresh`
- `ignore_rules`
- `security_updates_only`
- `base_commit_sha`
- `status`

## Components

| Component | Responsibility |
| --- | --- |
| `Updater::UpdateCycleScheduler` | Logical coordinator. Creates GoodJob phase batches and calls item scheduler services inside them. |
| `UpdateCyclePhaseJob` | GoodJob batch callback job. Advances from refresh to version update, then from version update to security backfill. |
| `Updater::ExistingMergeRequestRefreshScheduler` | Enqueues targeted refresh runs for MRs that were open before the main update run starts. |
| `Updater::VersionUpdateScheduler` | Enqueues the standard full version update run. |
| `Updater::SecurityBackfillScheduler` | Computes vulnerable dependencies not covered by main allow rules and enqueues one backfill run when needed. |
| `UpdateRunnerJob` | Creates `Update::Run` with display metadata and behavioral targeting arguments, then starts the updater container. |
| `PostUpdateHooksJob` | GoodJob batch callback job. Runs cycle-level post-update hooks after the terminal phase finishes. |
| `Dependabot::Job::JsonBuilder` | Builds upstream job JSON from explicit behavioral fields and targeting data. |

## UpdateRunnerJob Contract

`UpdateRunnerJob` should accept `name` for display and `updating_pull_request` for upstream behavior:

```ruby
def perform(
  job_id,
  name: "version_update",
  dependency_names: nil,
  dependency_group_to_refresh: nil,
  updating_pull_request: false,
  security_updates_only: false,
  ignore_rules: false
)
```

Run creation uses the same arguments:

```ruby
update_job.runs.create!(
  name: name,
  status: Update::Run::RUNNING,
  dependency_names: Array(dependency_names),
  dependency_group_to_refresh: dependency_group_to_refresh,
  updating_pull_request: updating_pull_request,
  ignore_rules: ignore_rules,
  security_updates_only: security_updates_only
)
```

The current GoodJob concurrency key of `update_job:#{arguments.first}` should stay in place as a safety backstop. GoodJob batch callbacks control phase ordering.

## Cycle Flow

### Scheduled Cycle

```text
DynamicJobSchedulerJob
  -> Updater::UpdateCycleScheduler.call(update_job:)
       -> refresh GoodJob::Batch(on_finish: UpdateCyclePhaseJob)
            -> Updater::ExistingMergeRequestRefreshScheduler.call(update_job:)

UpdateCyclePhaseJob(next_phase: "version_update")
  -> version GoodJob::Batch(on_success: UpdateCyclePhaseJob)
       -> Updater::VersionUpdateScheduler.call(update_job:)

UpdateCyclePhaseJob(next_phase: "security_backfill")
  -> security GoodJob::Batch(on_finish: PostUpdateHooksJob)
       -> Updater::SecurityBackfillScheduler.call(update_job:)
```

The security backfill scheduler runs as the last cycle phase. It reads the latest `Update::Job#dependencies`, which the version update phase refreshes through the `update_dependency_list` callback.

Existing MR refresh runs must be enqueued in the first phase so they only target MRs that existed before the cycle started.

### Ordering

Order matters:

1. Existing MR refresh.
2. Standard full version update.
3. Security backfill, only when needed.

GoodJob batch callbacks advance phases:

- Refresh phase uses `on_finish`, so refresh failures do not block the main version update.
- Version phase uses `on_success`, so security backfill only runs after the version update job succeeds.
- Security backfill phase is terminal and runs post-update hooks through `PostUpdateHooksJob` on finish.

`UpdateRunnerJob` concurrency still prevents simultaneous updater containers for the same update job. GoodJob documents that concurrency retries can change FIFO order, so phase sequencing belongs in batch callbacks.

### GoodJob Batch Contract

Use one GoodJob batch per phase. Batch properties should contain scalar values only, because GoodJob serializes properties through Active Job serialization and GlobalID records can become unloadable if deleted.

Batch properties:

```ruby
{
  "update_job_id" => update_job.id,
  "cycle_started_at" => cycle_started_at.iso8601,
  "phase" => "refresh",
  "next_phase" => "version_update"
}
```

Phase creation should use the documented `GoodJob::Batch` object API when properties are needed:

```ruby
batch = GoodJob::Batch.new
batch.description = "Dependency update refresh phase for update job #{update_job.id}"
batch.on_finish = "UpdateCyclePhaseJob"
batch.properties = {
  "update_job_id" => update_job.id,
  "cycle_started_at" => cycle_started_at.iso8601,
  "phase" => "refresh",
  "next_phase" => "version_update"
}
batch.add { Updater::ExistingMergeRequestRefreshScheduler.call(update_job: update_job) }
batch.enqueue
```

Scheduler services must enqueue `UpdateRunnerJob` calls inside `batch.add` so GoodJob attaches those jobs to the phase batch before `batch.enqueue` evaluates callbacks.

`UpdateCyclePhaseJob` accepts GoodJob's callback signature:

```ruby
def perform(batch, context)
  return unless context[:event].in?(%i[finish success])

  update_job = Update::Job.find(batch.properties.fetch("update_job_id"))
  Updater::UpdateCycleScheduler.call(update_job: update_job, phase: batch.properties.fetch("next_phase"))
end
```

The callback receives batch context only. The next phase is determined by batch properties and callback event.

The terminal security backfill batch uses `on_finish: "PostUpdateHooksJob"`. GoodJob enqueues batch callbacks even when a batch contains no jobs, so post-update hooks still run when the security backfill planner has no targets.

## Phase 1: Existing Merge Request Refresh

The first phase refreshes MRs that already existed before the cycle's full update run. It must run before the full update to avoid refreshing MRs just created by that full update.

Rules:

- Refresh open ungrouped MRs with one physical run per MR.
- Refresh open grouped MRs with one physical run per group name and directory set.
- Snapshot the open MR relation before enqueueing the version update run.
- Use targeted refresh jobs for MR refresh; upstream treats `existing-pull-requests` as duplicate-suppression metadata.
- Manual recreate/comment-command flows can keep using direct targeted runs and do not need cycle scheduling.

Ungrouped scheduler call:

```ruby
UpdateRunnerJob.perform_later(
  update_job.id,
  name: "merge_request_refresh",
  dependency_names: merge_request.dependency_names,
  updating_pull_request: true,
  security_updates_only: merge_request.vulnerabilities.any?,
  ignore_rules: refresh_ignore_rules?(merge_request)
)
```

Grouped scheduler call:

```ruby
UpdateRunnerJob.perform_later(
  update_job.id,
  name: "grouped_merge_request_refresh",
  dependency_names: merge_request.dependency_names,
  dependency_group_to_refresh: merge_request.dependency_group_name,
  updating_pull_request: true,
  security_updates_only: merge_request.vulnerabilities.any?,
  ignore_rules: false
)
```

Generated job JSON for ungrouped refresh:

```json
{
  "dependencies": ["rails"],
  "updating-a-pull-request": true,
  "security-updates-only": false
}
```

Generated job JSON for grouped refresh:

```json
{
  "dependencies": ["rails", "rack"],
  "dependency-group-to-refresh": "production-minor-patch",
  "updating-a-pull-request": true,
  "security-updates-only": false
}
```

`refresh_ignore_rules?` should preserve current behavior:

- Manual MR recreate/comment-command refresh uses `ignore_rules: true`.
- Scheduled refresh uses normal ignore rules unless a configured app option explicitly says otherwise.

## Phase 2: Standard Full Version Update

The second phase runs the normal configured update.

Scheduler call:

```ruby
UpdateRunnerJob.perform_later(
  update_job.id,
  name: "version_update"
)
```

Run fields:

```ruby
name: "version_update"
dependency_names: []
dependency_group_to_refresh: nil
updating_pull_request: false
security_updates_only: false
ignore_rules: false
```

Generated job JSON keeps current behavior:

```json
{
  "security-updates-only": false,
  "updating-a-pull-request": false,
  "dependencies": null,
  "allowed-updates": [{ "dependency-type": "direct" }],
  "existing-pull-requests": [
    { "pr-number": 1, "dependencies": [{ "dependency-name": "rails", "dependency-version": "7.1.0" }] }
  ]
}
```

Keep `existing-pull-requests` populated for duplicate suppression.

The `update_dependency_list` callback persists the current dependency snapshot on `Update::Job#dependencies`. The security backfill phase uses that snapshot.

## Phase 3: Security Backfill

The third phase updates vulnerable dependencies that the main version update run will not cover. It complements the main run.

The backfill scheduler runs in the final GoodJob batch phase after the version update phase succeeds. It computes target dependency names before creating the upstream run, passes only vulnerable uncovered dependencies, and skips backfill when the main run already covers the vulnerable dependency set.

Inputs:

- `Update::Job#dependencies`, refreshed by the phase 2 dependency list callback.
- Active `Vulnerability` records for the update job's advisory ecosystem.
- The update job's package manager, directory, and config entry.
- Existing open MRs for duplicate suppression and optional target pruning.

Target resolution:

1. Return no targets when `security-updates: false` for the config entry.
2. Convert persisted dependency entries into dependency-like objects with `name`, `version`, and `requirements`.
3. Match dependencies to active advisories by normalized package name.
4. Keep a dependency when at least one advisory affects its current version.
5. Determine whether the main version update run already covers that dependency under normal `allow` rules.
6. Drop dependencies covered by the main version update run.
7. Keep vulnerable direct and indirect dependencies not covered by main `allow` rules.
8. Drop dependencies with no known version unless the ecosystem requires a fallback run and upstream can handle that state.
9. Optionally drop dependencies already covered by an open MR that fixes the matching advisory.

Main-run coverage means the dependency would be selected by the version update job's normal `allowed-updates` rules.

Examples:

- Default `allow` is direct-only, so vulnerable indirect dependencies are backfill targets.
- `allow: [{ dependency-type: "all" }]` covers direct and indirect dependencies, so no security backfill run is needed for dependencies matched by that rule.
- Separate `direct` and `indirect` allow rules also cover both dependency types and should skip backfill for matching dependencies.
- A package-name allow rule covers only matching vulnerable dependencies; non-matching vulnerable dependencies remain backfill targets.
- If an allow rule has `update-type` restrictions, treat the dependency as not guaranteed to be covered unless the app can prove the security fix fits that update type. This favors security coverage over avoiding a backfill run.

If all vulnerable dependencies are covered by the main run, skip the security backfill run and log the skipped reason.

Scheduler call when targets exist:

```ruby
UpdateRunnerJob.perform_later(
  update_job.id,
  name: "security_backfill",
  dependency_names: security_backfill_dependency_names,
  updating_pull_request: false,
  security_updates_only: true,
  ignore_rules: false
)
```

Generated job JSON:

```json
{
  "dependencies": ["rack", "nokogiri"],
  "security-updates-only": true,
  "updating-a-pull-request": false,
  "allowed-updates": [{ "dependency-type": "all" }],
  "security-advisories": [
    {
      "dependency-name": "rack",
      "affected-versions": ["< 2.2.8.1"],
      "patched-versions": ["2.2.8.1"],
      "unaffected-versions": []
    }
  ]
}
```

The security backfill run must pass only vulnerable dependency names that the main run will not cover. This avoids broad indirect dependency updates, avoids duplicate work when `allow` already covers direct and indirect dependencies, and reduces noisy security errors.

Expected MR behavior:

- Without dependency groups, upstream generally creates one MR per vulnerable backfill dependency.
- With dependency groups that apply to `security-updates`, upstream can create grouped security MRs.
- The app should not force all vulnerabilities into one MR unless the user's config defines a security group.

## Job JSON Rules

`Dependabot::Job::JsonBuilder` must be run-name agnostic. It should derive upstream fields from:

- `dependency_names`
- `dependency_group_to_refresh`
- `updating_pull_request`
- `security_updates_only`
- `ignore_rules`
- configured `allow`, groups, registries, cooldown, and versioning rules

`JsonBuilder` reads behavioral fields and targeting data. Run names remain UI, log, metric, and post-run hook metadata outside job JSON construction.

### Existing Ungrouped MR Refresh

- Use target dependency names from the run.
- `updating_pull_request` is true.
- `updating-a-pull-request` is true.
- `security-updates-only` mirrors whether the target MR is a security MR.
- Use existing open MRs so upstream can decide update vs supersede.

### Existing Grouped MR Refresh

- Use target dependency names from the run.
- Set `dependency-group-to-refresh`.
- `updating_pull_request` is true.
- `updating-a-pull-request` is true.
- `security-updates-only` mirrors whether the target group MR is a security MR.

### Standard Version Update

- Use configured `allow` and `ignore` rules.
- `updating_pull_request` is false.
- `security-updates-only` is false.
- `dependencies` is empty.
- Include existing open MRs for duplicate suppression.

### Security Backfill

- Use target vulnerable dependency names from `Updater::SecurityBackfillScheduler`.
- `updating_pull_request` is false.
- `security-updates-only` is true.
- `updating-a-pull-request` is false because this run creates security update PRs.
- Override `allowed-updates` to allow all dependency types unless there is a security-specific app setting.
- Keep `ignore-conditions` unless the app has explicit security-ignore bypass behavior. Upstream security updates already report ignored updates as security errors.
- Include only advisories relevant to target dependencies.

## Failure Handling

Each physical `Update::Run` keeps its current callback-driven status and logs. GoodJob tracks batch and phase execution internally.

Behavior:

- Refresh run failures are visible as failed or warning runs named `merge_request_refresh` or `grouped_merge_request_refresh`.
- Refresh phase uses `on_finish`, so failed refresh jobs still allow the version update phase.
- The version update run remains the primary scheduled run and is named `version_update`.
- Version phase uses `on_success`, so security backfill follows successful version update jobs.
- Version update with an empty or fully-covered dependency snapshot advances to the terminal security phase with no backfill jobs.
- Security backfill planner with no targets ends the cycle without a `security_backfill` run.
- Security backfill run failures are visible as failed or warning runs named `security_backfill`.
- Terminal security backfill batch finish enqueues `PostUpdateHooksJob`, including cycles where the planner created no jobs.

This preserves the existing run history model and avoids frontend cycle aggregation while using GoodJob batch state for internal phase chaining.

## Post-Update Hooks

Post-update hooks run from the terminal GoodJob batch callback.

`PostUpdateHooksJob` should accept GoodJob's batch callback signature:

```ruby
def perform(batch, context)
  return unless context[:event] == :finish

  update_job = Update::Job.find(batch.properties.fetch("update_job_id"))
  cycle_started_at = Time.zone.parse(batch.properties.fetch("cycle_started_at"))
  cycle_runs = update_job.runs.where(created_at: cycle_started_at..)

  SERVICES.each { |service| service.call(update_job: update_job, runs: cycle_runs) }
end
```

Hook services should accept cycle-level inputs:

- `update_job:` for project, ecosystem, directory, and config context.
- `runs:` for physical run results created during the cycle.

The internal `mark_as_processed` callback should only update physical run state: `base_commit_sha`, `updater_finished`, and standalone-mode final status. Service-mode post-update hooks are scheduled by the terminal GoodJob batch, not by `mark_as_processed`.

Cycle-level hook examples:

- Obsolete MR cleanup runs after refresh, version update, and security backfill phases have finished.
- Vulnerability issue creation considers security backfill results.
- Run-log summary hooks can inspect the cycle run set.

## UI Behavior

The frontend can continue listing `Update::Run` records. It only needs the new `name` field exposed in run serializers.

Suggested display labels:

| Run name | UI label |
| --- | --- |
| `merge_request_refresh` | Existing MR refresh |
| `grouped_merge_request_refresh` | Existing grouped MR refresh |
| `version_update` | Dependency update |
| `security_backfill` | Security backfill |

Run history remains the UI surface for update activity.

## Migration Plan

1. Add `name` and `updating_pull_request` columns to `update_runs`.
2. Expose `name` in run entities/serializers used by the existing UI.
3. Update `UpdateRunnerJob` to accept `name:` and `updating_pull_request:` and persist both on the created run.
4. Add `Updater::ExistingMergeRequestRefreshScheduler` for ungrouped and grouped open MRs.
5. Add `Updater::VersionUpdateScheduler` for the normal full update run.
6. Add `Updater::SecurityBackfillScheduler` that computes vulnerable direct and indirect dependency names not covered by main version update rules.
7. Add `UpdateCyclePhaseJob` as the GoodJob batch callback that advances to the next phase from batch properties.
8. Add `Updater::UpdateCycleScheduler` that creates refresh, version update, and security backfill GoodJob phase batches.
9. Update `DynamicJobSchedulerJob` to schedule update cycles through `Updater::UpdateCycleScheduler`.
10. Make `JsonBuilder` use `updating_pull_request` and targeting fields.
11. Refactor `PostUpdateHooksJob` into the terminal GoodJob batch callback.
12. Update post-update hook services to accept `update_job:` and cycle `runs:`.
13. Remove service-mode post-update hook enqueueing from `Updater::Callbacks::MarkAsProcessed`.

## Testing Strategy

### Unit Tests

- `UpdateRunnerJob` persists the provided `name` and `updating_pull_request` on `Update::Run`.
- `ExistingMergeRequestRefreshScheduler` creates one job call per ungrouped open MR with `updating_pull_request: true`.
- `ExistingMergeRequestRefreshScheduler` creates one job call per grouped MR group with `updating_pull_request: true`.
- `VersionUpdateScheduler` creates one job call with `name: "version_update"` and no dependencies.
- `SecurityBackfillScheduler` returns vulnerable direct and indirect dependencies excluded by main `allow` rules.
- `SecurityBackfillScheduler` ignores non-vulnerable indirect dependencies.
- `SecurityBackfillScheduler` returns no targets when main `allow` rules cover direct and indirect dependencies.
- `SecurityBackfillScheduler` honors `security-updates: false`.
- `SecurityBackfillScheduler` accepts `update_job:`.
- `UpdateCycleScheduler` creates a refresh batch with `on_finish: "UpdateCyclePhaseJob"`.
- `UpdateCycleScheduler` creates a version update batch with `on_success: "UpdateCyclePhaseJob"`.
- `UpdateCycleScheduler` creates a terminal security backfill batch with `on_finish: "PostUpdateHooksJob"`.
- `JsonBuilder` emits `updating-a-pull-request` from `updating_pull_request`.
- `Updater::Callbacks::MarkAsProcessed` records run completion state and does not enqueue `PostUpdateHooksJob` in service mode.
- Post-update hook services receive `update_job:` and cycle `runs:`.

### Job Tests

- Dynamic scheduler calls `UpdateCycleScheduler`.
- `UpdateCyclePhaseJob` advances from refresh batch finish to the version update phase.
- `UpdateCyclePhaseJob` advances from version update batch success to the security backfill phase.
- `PostUpdateHooksJob` runs from terminal batch finish and calls hook services with the cycle run set.
- `PostUpdateHooksJob` runs when the security backfill batch has no jobs.
- Failed or discarded version update batch does not enqueue security backfill.

### Integration Tests

- A scheduled cycle with an existing ungrouped MR enqueues a targeted refresh run in the refresh batch before the version update batch starts.
- A scheduled cycle with an existing grouped MR enqueues a grouped refresh run in the refresh batch before the version update batch starts.
- A scheduled cycle with a vulnerable indirect dependency creates one `security_backfill` run when config `allow` only permits direct dependencies.
- A scheduled cycle with `allow` configured for all direct and indirect dependencies does not create a `security_backfill` run for those dependencies.
- A scheduled cycle with non-vulnerable indirect dependencies does not include those names in the security backfill run.
- A scheduled cycle runs post-update hooks after the terminal security backfill batch finishes.
- Existing run UI displays the new `name` field.

## Risks

### Batch Callback Semantics

GoodJob batch callbacks are asynchronous and documented as work in progress. They improve phase ordering compared with relying on FIFO queue behavior, but they should be used narrowly.

Mitigation: use one callback per phase, store only scalar IDs in batch properties, and keep `UpdateRunnerJob` concurrency scoped by update job id as a safety backstop.

### Upstream Multi-Dependency Security Routing

Multiple security target dependencies route through upstream grouped/all-version logic. The app must pass only vulnerable names excluded from the main run and must test that non-target dependencies are not updated.

Mitigation: start with one batched security backfill run containing only vulnerable backfill target names. If upstream behavior updates beyond those names, split security targets into smaller runs or add a security group only when config requests grouped security MRs.

### Stale Dependency Snapshot

Security planning depends on `Update::Job#dependencies` from the latest dependency list callback.

Mitigation: run security planning only in the final GoodJob phase after the version update batch succeeds. If no fresh data is available, skip and log an explicit warning.

### More Physical Runs

One logical cycle can create multiple updater containers.

Mitigation: run names make this visible in the existing UI.

### Duplicate PRs

Security and version runs can overlap in target dependencies if coverage detection is wrong.

Mitigation: keep `existing-pull-requests` populated in every generated job JSON and compute security backfill targets from both advisory match and main-rule coverage.

## Open Questions

1. Should scheduled MR refresh bypass ignore rules, or should bypass remain limited to manual recreate/comment-command flows?
2. Should security backfill run failures affect the displayed status of the main `version_update` run, or remain separate run history entries only?
3. Should the UI label run names with short static strings, or expose raw names first and polish labels later?
