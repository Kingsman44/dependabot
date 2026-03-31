# Group Dependency Updates — Design Spec

**Date**: 2026-03-31
**Scope**: Core group PR creation (no refresh, no multi-directory merge, no pattern specificity)
**Approach**: Separate GroupRunner service with in-process orchestration

## Background

dependabot-core's updater supports grouping multiple dependencies into a single PR based on
pattern-matching rules in `dependabot.yml`. This project currently processes dependencies
one-by-one, creating individual MRs. Groups are already parseable from YAML config
(`Options::DependencyGroups`) and there is a stub `dependency_groups` method on `Update::Base`,
but neither is wired into the update flow.

### How dependabot-core Implements Groups

Key files in dependabot-core's updater:

| Component                      | Responsibility                                                                                                                                                  |
| ------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `DependencyGroup` (core gem)   | Value object: name, rules (`patterns`, `exclude-patterns`, `dependency-type`, `update-types`), matched deps. Uses wildcard matching via `wildcard_matcher` gem. |
| `DependencyGroupEngine`        | Assigns dependencies to groups. Unmatched deps go to `ungrouped_dependencies`.                                                                                  |
| `GroupUpdateAllVersions`       | Top-level orchestrator. Processes groups first (one PR each), then ungrouped deps individually.                                                                 |
| `CreateGroupUpdatePullRequest` | Creates a single PR for one group.                                                                                                                              |
| `GroupUpdateCreation` (mixin)  | Core logic: iteratively updates each dep, re-parses files after each to capture side effects. Uses `DependencyGroupChangeBatch` to accumulate changes.          |
| `DependencyGroupChangeBatch`   | Tracks evolving file state as multiple deps are updated sequentially.                                                                                           |
| `GroupDependencySelector`      | Post-processing filter ensuring only group-eligible deps are in the PR.                                                                                         |
| `DependencyGroupStrategy`      | Branch naming: `<group_name>-<digest>` format.                                                                                                                  |

**Error handling is resilient**: if one dep fails, others continue. Failed deps are still
marked "handled" to prevent individual PRs.

## Architecture

### Updated Flow

```
Runner#update
  ├── Build DependencyGroup objects from config_entry[:groups]
  ├── Assign dependencies to groups (first match wins)
  ├── For each group with dependencies:
  │     ├── Check MR limits (group MR counts as 1)
  │     └── GroupRunner.call(group, dependencies, files, ...)
  │           ├── For each dependency in group:
  │           │     ├── Get current files from GroupChangeBatch
  │           │     ├── Re-parse files to get fresh dependency state
  │           │     ├── Run Update::Checker with current files
  │           │     ├── If updatable: run FileUpdater, merge into batch
  │           │     └── On error: log, continue to next dep
  │           ├── Build GroupedUpdate from accumulated changes
  │           └── Create single MR via MergeRequest::CreateService
  ├── For ungrouped dependencies (excluding handled):
  │     └── process_dependency (existing per-dep flow, unchanged)
  └── Track handled_dependencies to prevent duplicates
```

### Re-parsing Between Updates

When updating dependency A changes the lockfile, dependency B's available versions may shift.
The `GroupChangeBatch` tracks current file state and provides it for the next dependency's
checker. Each subsequent dependency sees files as they would be after all prior group updates.

### Group Assignment

1. Build `Dependabot::DependencyGroup` objects from `config_entry[:groups]` (using existing
   `Base#dependency_groups` method)
2. For each dependency, test against each group's `contains?` method (wildcard matching
   from dependabot-core)
3. A dependency goes into the **first matching group** (single group membership for initial
   implementation)
4. Unmatched dependencies are processed individually as today

## New Components

### `Dependabot::Update::GroupRunner` (Service)

**Location**: `app/services/dependabot/update/group_runner.rb`

Inherits from `ApplicationService`. Receives a group's dependencies, dependency files, and
shared context. Orchestrates iterative update within a single group.

```ruby
# Inputs:
#   group: Dependabot::DependencyGroup
#   dependencies: Array<Dependabot::Dependency>
#   dependency_files: Array<Dependabot::DependencyFile>
#   config_entry:, repo_contents_path:, credentials:, ignore_rules:

# Outputs:
#   GroupedUpdate value object (updated_dependencies, updated_files, group)
#   or nil if no updates were possible
```

**Flow**:

1. Create `GroupChangeBatch` initialized with original dependency files
2. For each dependency:
   - Get current files from batch (reflecting prior updates)
   - Re-parse files via `Dependabot::FileParsers` to get fresh dependency state
   - Find matching dependency in re-parsed results (by name)
   - Run `Update::Checker.call(...)` with current files
   - Apply `update-types` semver filtering if configured on the group
   - If updatable: run `Dependabot::FileUpdaters` to get updated files, merge into batch
   - On error: log error, continue to next dependency
3. Return `GroupedUpdate` from batch, or nil if nothing updated

### `Dependabot::Update::GroupChangeBatch` (Value Object)

**Location**: `app/value_objects/dependabot/update/group_change_batch.rb`

Tracks evolving state of dependency files as multiple dependencies are updated sequentially
within a group.

```ruby
# State:
#   @current_files: Hash<String, DependencyFile>  (path => file, mutated after each merge)
#   @updated_dependencies: Array<Dependabot::Dependency>
#   @updated_files: Array<Dependabot::DependencyFile>  (only changed files)

# Methods:
#   current_files -> Array<DependencyFile>
#   merge(updated_dependency) -> void
#   any_updates? -> Boolean
#   to_grouped_update(group:) -> GroupedUpdate
```

### `Dependabot::GroupedUpdate` (Value Object)

**Location**: `app/value_objects/dependabot/grouped_update.rb`

Container wrapping combined result of a group update. Implements the same interface as
`UpdatedDependency` so `MergeRequest::CreateService` can accept either without branching.

```ruby
# Attributes:
#   group: Dependabot::DependencyGroup
#   updated_dependencies: Array<Dependabot::Dependency>
#   updated_files: Array<Dependabot::DependencyFile>
#   directory: String
#
# Interface methods:
#   name -> String (group name)
#   updates? -> Boolean
#   vulnerable? -> Boolean (true if any dep is vulnerable)
#   auto_mergeable? -> Boolean
#   fixed_vulnerabilities -> Hash
#   actual_vulnerabilities -> Array
#   directory -> String
```

## Changes to Existing Components

### `Runner#update`

Add group detection before the dependency loop:

1. If `dependency_groups` is present (non-nil, non-empty):
   - Partition dependencies into grouped/ungrouped using `DependencyGroup#contains?`
   - For each group with assigned dependencies:
     - Check MR limits via `create_mr?`
     - Call `GroupRunner.call(...)` with the group's dependencies and current files
     - If result is non-nil, create MR via `create_dependency_update_mr`
     - Add all group dependency names to `handled_dependencies` set (whether updated or not)
   - For remaining ungrouped dependencies (excluding handled):
     - Process individually via existing `process_dependency`
2. If no groups configured: existing flow unchanged

### `MergeRequest::CreateService`

Accept `GroupedUpdate` as the `updated_dependency` parameter. The service already works with
`updated_dependency.updated_dependencies` (an array), so the main change is that
`GroupedUpdate` provides multiple dependencies where `UpdatedDependency` typically provides
one lead dependency + transitive updates.

### `Gitlab::MergeRequest::Creator`

When the `updated_dependency` responds to `group` (i.e., it's a `GroupedUpdate`), pass
`dependency_group: updated_dependency.group` to `Dependabot::PullRequestCreator`. This
triggers dependabot-core's `DependencyGroupStrategy` for branch naming
(`<group_name>-<md5_digest>`) and group-style PR titles/descriptions.

### `configuration.schema.json`

Add `groups` property to `ecosystem-config`:

```json
"groups": {
  "type": "object",
  "additionalProperties": {
    "type": "object",
    "properties": {
      "patterns": { "type": "array", "items": { "type": "string" } },
      "exclude-patterns": { "type": "array", "items": { "type": "string" } },
      "dependency-type": { "type": "string", "enum": ["production", "development"] },
      "update-types": {
        "type": "array",
        "items": { "type": "string", "enum": ["major", "minor", "patch"] }
      }
    }
  }
}
```

## MR Limits

Each group MR counts as **one** against `open_merge_requests_limit`, regardless of how many
dependencies it contains. The limit check in `Runner#create_mr?` works unchanged — group MRs
are tracked the same way as individual MRs in the `created_mrs` set.

## Error Handling

### Individual Dependency Failure Within a Group

Log the error, skip the dependency, continue processing remaining dependencies. The group MR
is still created with whatever deps succeeded. This matches dependabot-core's resilient
approach.

### All Dependencies in a Group Fail

`GroupRunner` returns nil. Runner logs a warning. No MR created for that group.

### MR Creation Failure for a Group

Same as today's individual MR failure handling: caught in `Runner#create_dependency_update_mr`,
error is captured via `capture_error`, returns `SYSTEM_FAILURE`.

### File Re-parsing Failure

Treated as a dependency-level error: skip that dependency, continue with others in the group.

## Handled Dependencies Tracking

To prevent a dependency from appearing in both a group MR and an individual MR:

- When a dependency is processed by `GroupRunner` (whether successfully updated or not),
  it's added to a `handled_dependencies` set on the Runner
- In the ungrouped processing phase, handled dependencies are excluded from iteration
- This matches dependabot-core's approach where even failed group deps are marked handled

## MergeRequest Model

Add a `dependency_group` string column to the `merge_requests` table. For group MRs, this
stores the group name (e.g., `"rails-dependencies"`). For individual MRs, it remains `nil`.
This enables querying group MRs directly (e.g., finding open MRs for a specific group) and
avoids encoding group info into `main_dependency` with a prefix convention that would need
to be refactored later for the refresh feature.

Migration: `add_column :merge_requests, :dependency_group, :string, null: true`

The `MergeRequest` model gains a `group?` convenience method (`dependency_group.present?`).
The `persist_mr` method in `Gitlab::MergeRequest::Creator` sets `dependency_group` from the
`GroupedUpdate#group` name when persisting a group MR.

## Configuration Format

```yaml
version: 2
updates:
  - package-ecosystem: "bundler"
    directory: "/"
    groups:
      rails-dependencies:
        patterns:
          - "rails*"
          - "activerecord"
        exclude-patterns:
          - "rails-deprecated-*"
        dependency-type: production
        update-types:
          - minor
          - patch
      testing-tools:
        patterns:
          - "rspec*"
          - "factory_bot*"
```

## Testing Strategy

### Unit Tests

1. **`GroupRunner` spec**: updates multiple deps, skips up-to-date deps, continues on
   individual failure, returns nil when no updates, re-parses files between updates, respects
   update-types filtering.

2. **`GroupChangeBatch` spec**: initializes with files, merges changes correctly, returns
   current state, `any_updates?` behavior, `to_grouped_update` builds correct value object.

3. **`GroupedUpdate` spec**: correct interface delegation, `updates?`/`vulnerable?` behavior.

4. **Modified `Runner` spec**: delegates to GroupRunner when groups configured, processes
   ungrouped individually, handled deps excluded from ungrouped, MR limits apply, no groups =
   existing behavior unchanged.

5. **Modified `CreateService` spec**: works with GroupedUpdate input.

6. **Schema validation spec**: valid/invalid group config.

### Integration Tests

End-to-end test with a config containing groups, verifying correct number of MRs would be
created (tagged `integration`).

## Future Work (Out of Scope)

The following features are implemented in dependabot-core but excluded from this initial scope.
Each section describes what the feature does and how dependabot-core implements it, to inform
future design work.

### Refresh/Update Existing Group PRs

When dependencies in an already-open group MR receive newer versions, the MR needs updating.
In dependabot-core, `RefreshGroupUpdatePullRequest` handles this with a three-way decision:

- **Update**: Same dependencies at same versions — rebase/update the existing MR branch via
  `service.update_pull_request`.
- **Replace**: The set of dependencies changed (e.g., a dep was removed from the group config)
  — close the old MR with reason `:dependencies_changed` and create a new one.
- **Supersede**: Same dependencies but different versions — create a new MR and let the
  backend close the old one with a superseded message.

This is triggered by a separate job type where `job.dependency_group_to_refresh` is set and
`job.updating_a_pull_request?` is true. The `GroupUpdateRefreshing` mixin contains the
upsert logic. Implementation here would require tracking existing group PRs (likely via a
`dependency_group` column on `MergeRequest`) and a new trigger path that detects when a
refresh is needed.

### Multi-Directory Group Merging

When a project has multiple directories (e.g., monorepo with `apps/web/` and `apps/api/`),
dependabot-core can merge updates from multiple directories into a single group PR. In
`CreateGroupUpdatePullRequest#perform`, when `job.source.directories.count > 1`, it calls
`compile_all_dependency_changes_for(group)` per directory and then `merge_changes!` to
combine them. The `DependencyChange#merge_changes!` method deduplicates dependency files
across directories.

This does not fit the current architecture of this project. Although glob patterns and
multiple directories are supported in the config (`directories: ["apps/*"]`), `Cron::JobSync`
expands these into separate `Update::Job` records — one per directory. Each job runs
independently in its own container invocation with its own `Runner` instance. There is no
shared context across directories during execution, so a single group PR spanning multiple
directories is not possible without rearchitecting how jobs are scheduled and dispatched.
Supporting this would require either a higher-level orchestrator that coordinates across
directory-level jobs, or consolidating multi-directory configs into a single job.

### Pattern Specificity Resolution

When a dependency matches multiple groups, dependabot-core uses `PatternSpecificityCalculator`
to assign it to the most specific group. The scoring hierarchy:

- Explicit group members / exact pattern match: 1000 points
- Patterns without wildcards: 500 points
- No patterns defined (catch-all): 500 points
- Patterns with wildcards: `100 - (wildcard_count * 10) + length_bonus`
- Universal wildcard `*`: 1 point

`GroupDependencySelector` applies this after compilation via `filter_to_group!`, removing
dependencies that belong to a more specific group. This is gated behind the
`:group_membership_enforcement` experiment flag in dependabot-core. Our initial implementation
uses first-match-wins instead, which is simpler but means config ordering matters.

### Security Group Updates

Groups can target security updates specifically via `applies-to: security-updates` in the
config. In dependabot-core, `DependencyGroupEngine` filters groups by `applies_to` based on
whether the job is a security update. `GroupUpdateAllVersions.applies_to?` returns true for
security-only jobs when there are groups with `applies-to: "security-updates"`. There is also
enhanced error reporting (`:enhanced_grouped_security_error_reporting` experiment) that
reports when security fixes are not possible, dependencies are up-to-date but still
vulnerable, or all versions are ignored despite active advisories.

### Frontend Display

The UI currently shows MRs with individual dependency info (name, from/to version). Group MRs
would need different presentation: showing the group name, listing all included dependencies
and their version bumps, and potentially showing which group config produced the MR. The
`ProjectDetailPage` and related components would need updates to render group MR cards
differently from individual ones.

## File Summary

| File                                                              | Action | Description                                    |
| ----------------------------------------------------------------- | ------ | ---------------------------------------------- |
| `app/services/dependabot/update/group_runner.rb`                  | Create | Group update orchestrator service              |
| `app/value_objects/dependabot/update/group_change_batch.rb`       | Create | Tracks evolving file state during group update |
| `app/value_objects/dependabot/grouped_update.rb`                  | Create | Combined update result value object            |
| `db/migrate/*_add_dependency_group_to_merge_requests.rb`          | Create | Add dependency_group column to merge_requests  |
| `app/models/merge_request.rb`                                     | Modify | Add group? method, dependency_group attribute  |
| `app/services/dependabot/update/runner.rb`                        | Modify | Add group detection, delegation, handled deps  |
| `app/services/dependabot/merge_request/create_service.rb`         | Modify | Accept GroupedUpdate                           |
| `app/services/gitlab/merge_request/creator.rb`                    | Modify | Pass dependency_group to PullRequestCreator    |
| `config/schemas/dependabot/configuration.schema.json`             | Modify | Add groups schema                              |
| `spec/services/dependabot/update/group_runner_spec.rb`            | Create | GroupRunner tests                              |
| `spec/value_objects/dependabot/update/group_change_batch_spec.rb` | Create | GroupChangeBatch tests                         |
| `spec/value_objects/dependabot/grouped_update_spec.rb`            | Create | GroupedUpdate tests                            |
| `spec/services/dependabot/update/runner_spec.rb`                  | Modify | Add group-related tests                        |
| `spec/services/dependabot/merge_request/create_service_spec.rb`   | Modify | Add GroupedUpdate tests                        |
