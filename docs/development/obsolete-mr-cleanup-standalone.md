# Obsolete MR Cleanup in Standalone Mode — Design Spec

**Date**: 2026-04-04
**Scope**: Close obsolete merge requests when running in standalone mode (GitLab CI)
**Approach**: Refactor `ObsoleteMrCleanup` to use `ServiceModeConcern` with GitLab API title search in base class

## Background

In standalone mode (CI-based, no database), when a dependency is manually updated or updated via
another merged MR, Dependabot detects the dependency is up-to-date but does NOT close the obsolete
MR it previously created. The `ObsoleteMrCleanup` service is entirely skipped in standalone mode
(`return if AppConfig.standalone?`) because it relies on database queries via
`project.open_dependency_merge_requests(dep_name, directory)` to find existing open MRs.

Superseded MR cleanup (when a new MR replaces an older one for the same dependency) already works
in standalone mode. `Gitlab::MergeRequest::Creator` uses a GitLab API title search to find and
close superseded MRs without a database. The same approach can be applied to obsolete MR cleanup.

GitLab issue: https://gitlab.com/dependabot-gitlab/dependabot/-/work_items/563

## Architecture

### ServiceModeConcern Pattern

Refactor `ObsoleteMrCleanup` to use the `ServiceModeConcern` pattern, matching how
`Gitlab::MergeRequest::Creator` (base = API search) vs `ServiceMode::Creator` (DB query) already
separates standalone and service mode logic.

**Base class** (`Dependabot::Update::Operations::ObsoleteMrCleanup`):

- Removes the `AppConfig.standalone?` guard
- Includes `ServiceModeConcern` to conditionally prepend the service mode override
- Implements standalone mode logic: finds obsolete MRs via GitLab API title search
- Works with GitLab API `ObjectifiedHash` response objects (`.iid`, `.source_branch`)
- No `mr_state_in_sync?` check needed (API results are already live state)

**ServiceMode module** (`Dependabot::Update::Operations::ServiceMode::ObsoleteMrCleanup`):

- Overrides MR lookup to use DB query (`project.open_dependency_merge_requests`)
- Overrides `close_mr` to additionally call `merge_request.close` on the DB record
- Retains `mr_state_in_sync?` check (since DB state can be stale relative to GitLab)

### Shared Title Matching Helper

The title-matching regex currently lives inline in `Gitlab::MergeRequest::Creator#title_matches?`
(lines 278-291). Both `Creator` and `ObsoleteMrCleanup` need the same matching logic. Extract it
into a shared helper module.

**`Dependabot::MrTitleHelper`** (`app/helpers/dependabot/mr_title_helper.rb`):

- `dependency_title_match?(title, dependency_name, directory)` — checks if a MR title matches a
  given dependency name
- Handles grouped dependencies (e.g., "Bump next, next-auth and next-intl")
- Prevents false matches on similar names (e.g., "next" does not match "next-auth")
- Supports directory suffixes (e.g., "in /apps/web")
- Regex pattern: `[Bb]ump {escaped_name}(?=[, ]|$)` with optional `in {directory}` matching

Both `Creator` and `ObsoleteMrCleanup` include this module to reuse the same logic.

### Data Flow

**Standalone mode:**

1. `Runner#process_dependency` detects dependency is up-to-date
2. Calls `ObsoleteMrCleanup.call(project, updated_dependency, directory)`
3. Base class searches GitLab API: `merge_requests(project.name, state: "opened",
scope: "created_by_me", in: "title", search: dep_name)`
4. Filters results using `dependency_title_match?` from the shared helper
5. For each match: removes branch via `BranchRemover`, posts closing comment via `Commenter`

**Service (deployed) mode:**

1. Same trigger as standalone
2. `ServiceMode::ObsoleteMrCleanup` overrides MR lookup to query DB:
   `project.open_dependency_merge_requests(dep_name, directory)`
3. Validates MR state is in sync with GitLab API (`mr_state_in_sync?`)
4. For each match: removes branch, posts comment, updates DB record state to closed

## Changes to Existing Components

| Component                       | Change                                                                                    |
| ------------------------------- | ----------------------------------------------------------------------------------------- |
| `ObsoleteMrCleanup`             | Add `ServiceModeConcern`, remove `standalone?` guard, implement GitLab API lookup + close |
| `Gitlab::MergeRequest::Creator` | Replace inline `title_matches?` regex with `MrTitleHelper#dependency_title_match?`        |

## Testing Strategy

### Unit Tests

1. **`MrTitleHelper` spec**: title matching for single deps, grouped deps, directory suffixes,
   similar-name prevention, case sensitivity.

2. **`ObsoleteMrCleanup` spec (standalone mode)**: API-based MR search, title filtering, branch
   removal, comment posting, dry-run skipping, up-to-date guard.

3. **`ObsoleteMrCleanup` spec (service mode)**: DB-based MR lookup, `mr_state_in_sync?` check,
   DB record state update on close.

4. **Modified `Creator` spec**: verify existing superseded MR tests still pass after helper
   extraction.

## File Summary

| File                                                                            | Action | Description                                          |
| ------------------------------------------------------------------------------- | ------ | ---------------------------------------------------- |
| `app/helpers/dependabot/mr_title_helper.rb`                                     | Create | Shared title matching helper module                  |
| `app/services/dependabot/update/operations/service_mode/obsolete_mr_cleanup.rb` | Create | Service mode override (DB-backed MR lookup + close)  |
| `app/services/dependabot/update/operations/obsolete_mr_cleanup.rb`              | Modify | Add ServiceModeConcern, implement standalone cleanup |
| `app/services/gitlab/merge_request/creator.rb`                                  | Modify | Replace inline regex with shared helper              |
| `spec/helpers/dependabot/mr_title_helper_spec.rb`                               | Create | Title matching helper tests                          |
| `spec/services/dependabot/update/operations/obsolete_mr_cleanup_spec.rb`        | Create | Obsolete MR cleanup tests (both modes)               |
