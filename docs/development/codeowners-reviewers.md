# CODEOWNERS-based Reviewer Assignment — Design Spec

**Date**: 2026-04-02
**Issue**: [#548](https://gitlab.com/dependabot-gitlab/dependabot/-/work_items/548)
**Scope**: Resolve reviewers and approvers from the repository's `CODEOWNERS` file based on files changed in the MR
**Approach**: New `CodeownersResolver` service that reads, parses, and matches CODEOWNERS rules against updated files

## Background

GitHub's native Dependabot [retired](https://github.blog/changelog/2025-04-29-dependabot-reviewers-configuration-option-being-replaced-by-code-owners/) the `reviewers` configuration option in favor of relying on `CODEOWNERS` for reviewer assignment. GitLab has native [Code Owners](https://docs.gitlab.com/user/project/codeowners/) support (Premium/Ultimate tier) that can enforce approval rules on protected branches. However, dependabot-gitlab currently only supports explicit `reviewers` and `approvers` lists in `dependabot.yml`.

This design adds support for resolving reviewers from the `CODEOWNERS` file, matching the files changed by a dependency update to ownership rules. The existing explicit `reviewers`/`approvers` options remain supported for users without GitLab Premium.

### Current Reviewer Flow

```
dependabot.yml
  reviewers: ["john_smith"]
  approvers: ["jane_smith"]
       │
       ▼
Dependabot::Options::Main#transform
  { reviewers: ["john_smith"], approvers: ["jane_smith"] }
       │
       ▼
Gitlab::MergeRequest::Creator#mr_options
  UserFinder.find(["john_smith"]) → [11]
  UserFinder.find(["jane_smith"]) → [12]
  Result: { reviewers: { reviewers: [11], approvers: [12] } }
       │
       ▼
Dependabot::PullRequestCreator (dependabot-core gem)
  → GitLab API: create_merge_request(..., reviewer_ids: [11])
  → GitLab API: create_merge_request_level_rule(..., user_ids: [12])
```

Key files in the current flow:

| File                                                  | Role                                                 |
| ----------------------------------------------------- | ---------------------------------------------------- |
| `app/value_objects/dependabot/options/main.rb`        | Passes `reviewers`/`approvers` from YAML config      |
| `app/finders/gitlab/user_finder.rb`                   | Resolves usernames → GitLab user IDs (cached 1 week) |
| `app/services/gitlab/merge_request/creator.rb`        | Builds `mr_options` hash with resolved user IDs      |
| `config/schemas/dependabot/configuration.schema.json` | Validates `reviewers`/`approvers` as `string[]`      |

## Configuration

### Polymorphic `reviewers` and `approvers` keys

Instead of introducing a separate `reviewers-from` option, the existing `reviewers` and
`approvers` keys are extended to accept either the current array of usernames **or** the
string `"codeowners"`. This makes the source of reviewer/approver assignment explicit and
mutually exclusive at the configuration level:

```yaml
version: 2
updates:
  - package-ecosystem: bundler
    directory: "/"
    schedule:
      interval: weekly

    # Option A: explicit usernames (current behavior, unchanged)
    reviewers:
      - john_smith
    approvers:
      - jane_smith

  - package-ecosystem: npm
    directory: "/"
    schedule:
      interval: weekly

    # Option B: resolve from CODEOWNERS file
    reviewers: codeowners
    approvers: codeowners
```

The two forms are mutually exclusive per key — you cannot mix an array and `"codeowners"`
for the same key. Each key is independent, so you can use CODEOWNERS for reviewers while
keeping an explicit list for approvers, or vice versa:

```yaml
# CODEOWNERS for reviewers, explicit list for approvers
reviewers: codeowners
approvers:
  - jane_smith
```

**Behavior:**

| `reviewers` value | Result                                   |
| ----------------- | ---------------------------------------- |
| Not set           | No reviewers assigned (current behavior) |
| `["user1"]`       | Use explicit list (current behavior)     |
| `"codeowners"`    | Resolve reviewers from CODEOWNERS file   |

The same table applies to `approvers`. When set to `"codeowners"`, the system:

1. Reads the `CODEOWNERS` file from the local repository clone
2. Matches updated files against CODEOWNERS rules
3. Resolves matched owners (users/groups) to GitLab user IDs
4. Assigns them as MR reviewers or approvers respectively

### Schema changes

Update the `reviewers` and `approvers` definitions in `configuration.schema.json` to use
`oneOf` for the polymorphic type:

```json
"reviewers": {
  "oneOf": [
    {
      "type": "array",
      "items": {
        "type": "string",
        "description": "Reviewers to add to the merge request.",
        "examples": ["dependabot"]
      }
    },
    {
      "type": "string",
      "enum": ["codeowners"],
      "description": "Resolve reviewers from the repository's CODEOWNERS file based on files changed in the update."
    }
  ]
},
"approvers": {
  "oneOf": [
    {
      "type": "array",
      "items": {
        "type": "string",
        "description": "Approvers to add to the merge request.",
        "examples": ["dependabot"]
      }
    },
    {
      "type": "string",
      "enum": ["codeowners"],
      "description": "Resolve approvers from the repository's CODEOWNERS file based on files changed in the update."
    }
  ]
}
```

## Architecture

### New Components

#### 1. `Codeowners::Resolver` service

**Location:** `app/services/codeowners/resolver.rb`

Orchestrates CODEOWNERS-based reviewer resolution. Reads the `CODEOWNERS` file from the
local repository clone (see [CODEOWNERS File Source](#codeowners-file-source)):

```ruby
module Codeowners
  class Resolver < ApplicationService
    # @param updated_files [Array<Dependabot::DependencyFile>]
    # @return [Array<String>] usernames/group paths of matched owners
    def initialize(updated_files:)
      @updated_files = updated_files
    end

    def call
      content = read_codeowners
      return [] unless content

      rules = Parser.new(content).parse
      Matcher.new(rules, file_paths).resolve
    end

    private

    def repo_contents_path
      RequestStore[:repo_contents_path]
    end
  end
end
```

#### 2. `Codeowners::Parser` value object

**Location:** `app/value_objects/codeowners/parser.rb`

Parses the `CODEOWNERS` file content into structured rules. The parser handles the full
[CODEOWNERS syntax](https://docs.gitlab.com/user/project/codeowners/reference/):

- Comments (`#` lines)
- Sections (`[Section name]`, `^[Optional]`, `[Section][N]`)
- Glob patterns (`*`, `**`, `*.rb`, `/docs/`)
- Multiple owners per rule (`@user`, `@group/subgroup`, `@@role`)
- Exclusion patterns (`!path`)

```ruby
module Codeowners
  class Parser
    Rule = Data.define(:pattern, :owners, :section, :exclusion)
    Section = Data.define(:name, :optional, :approvals_required, :default_owners)

    # @param content [String] raw CODEOWNERS file content
    def initialize(content)
      @content = content
    end

    # @return [Array<Rule>] parsed rules in order
    def parse
      # ...
    end
  end
end
```

**Alternative considered:** Using the `codeowners_rs` gem (Rust-based CODEOWNERS parser with Ruby
bindings). This would avoid reimplementing the parsing logic but adds a native extension dependency.
The CODEOWNERS format is well-documented and the subset we need (pattern matching + owner extraction)
is straightforward enough to implement directly. A custom parser also gives us full control over
edge cases and avoids the maintenance risk of a low-adoption gem.

#### 3. `Codeowners::Matcher` value object

**Location:** `app/value_objects/codeowners/matcher.rb`

Matches file paths against parsed CODEOWNERS rules and returns the set of owners:

```ruby
module Codeowners
  class Matcher
    # @param rules [Array<Codeowners::Parser::Rule>]
    # @param file_paths [Array<String>]
    def initialize(rules, file_paths)
      @rules = rules
      @file_paths = file_paths
    end

    # @return [Array<String>] unique owners for all matched files
    def resolve
      # For each file, find the last matching rule in each section
      # Collect all owners across sections
      # Return unique owner identifiers
    end
  end
end
```

**Matching semantics** (per GitLab docs):

- Rules are evaluated per-section; within a section, the **last matching rule** wins
- Across sections, matching rules from **all sections** contribute owners
- Exclusion patterns (`!path`) exempt files from requiring that section's approval
- Patterns follow `.gitignore`-style glob matching

#### 4. `Codeowners::OwnerResolver` service

**Location:** `app/services/codeowners/owner_resolver.rb`

Resolves owner identifiers from CODEOWNERS (`@user`, `@group/subgroup`, `@@role`) into a
categorized result usable by the MR creator:

```ruby
module Codeowners
  class OwnerResolver < ApplicationService
    Result = Data.define(:reviewers, :group_reviewers)

    # @param owners [Array<String>] raw owner strings from CODEOWNERS
    # @return [Result] resolved reviewer/group IDs
    def initialize(owners)
      @owners = owners
    end

    def call
      users = owners.select { |o| o.start_with?("@") && !o.start_with?("@@") && !o.include?("/") }
      groups = owners.select { |o| o.start_with?("@") && o.include?("/") }
      # @@role owners are ignored — roles map to project membership, not specific users

      Result.new(
        reviewers: UserFinder.find(users.map { |u| u.delete_prefix("@") }),
        group_reviewers: GroupFinder.find(groups.map { |g| g.delete_prefix("@") })
      )
    end
  end
end
```

**Note on `@@role` owners:** GitLab role-based code owners (`@@maintainer`, `@@developer`) map to
all project members with that role. Since dependabot cannot enumerate project members by role via
the API without additional permissions, role-based owners are logged as warnings and skipped.

**Note on group owners:** Group owners (`@group/subgroup`) can be resolved via the GitLab
Groups API (`GET /groups?search=...`). The group ID can then be passed to the MR approval rule
as `group_ids`. This requires the group to be [invited to the project](https://docs.gitlab.com/user/project/members/sharing_projects_groups/#invite-a-group-to-a-project).

#### 5. `Gitlab::GroupFinder` finder

**Location:** `app/finders/gitlab/group_finder.rb`

Resolves group paths to GitLab group IDs, following the same pattern as `UserFinder` —
inherits from `FinderBase` and caches results via `Rails.cache` for 1 week:

```ruby
module Gitlab
  class GroupFinder < FinderBase
    # @param [Array<String>] group_paths
    def initialize(group_paths)
      @group_paths = group_paths
    end

    # Get group ids
    #
    # @return [Array<Number>]
    def find
      return unless group_paths

      ids = group_paths.filter_map { |group| find_group(group) }
      ids.empty? ? nil : ids
    end

    private

    attr_reader :group_paths

    # Find group by full path
    #
    # @param [String] group_path
    # @return [Integer]
    def find_group(group_path)
      Rails.cache.fetch("group:#{group_path}", expires_in: 1.week) do
        log(:debug, "Running group search for #{group_path}")

        id = gitlab.group_search(group_path)&.find { |g| g.full_path == group_path }&.id
        log(:error, "Group '#{group_path}' not found!") unless id

        id
      end
    end
  end
end
```

Both `UserFinder` and `GroupFinder` use `Rails.cache` with a 1-week TTL. User and group IDs
rarely change, and the cache avoids redundant API calls across update runs for the same project.
The cache key for groups is prefixed with `group:` to avoid collisions with user cache entries.

### Modified Components

#### `Gitlab::MergeRequest::Creator`

The `reviewers` and `approvers` methods are updated to handle the polymorphic value —
either an array of usernames (current behavior) or the string `"codeowners"`:

```ruby
# app/services/gitlab/merge_request/creator.rb

def reviewers
  resolve_users_or_codeowners(config_entry[:reviewers])
end

def approvers
  resolve_users_or_codeowners(config_entry[:approvers])
end

# Resolve either an explicit username list or CODEOWNERS-based owners
#
# @param value [Array<String>, String, nil]
# @return [Array<Number>, nil]
def resolve_users_or_codeowners(value)
  case value
  when "codeowners"
    codeowners_result = Codeowners::Resolver.call(
      updated_files: updated_dependency.updated_files
    )
    owner_result = Codeowners::OwnerResolver.call(codeowners_result)
    @codeowners_group_reviewers = owner_result.group_reviewers
    owner_result.reviewers
  when Array
    UserFinder.find(value)
  end
end

def mr_options
  {
    label_language: true,
    assignees: assignees,
    reviewers: {
      approvers: approvers,
      reviewers: reviewers,
      # NEW: group approvers from CODEOWNERS
      group_approvers: codeowners_group_reviewers
    }.compact,
    milestone: milestone_id,
    commit_message_options: commit_message_options,
    author_details: author_details,
    **config_entry.slice(*MR_OPTIONS)
  }
end
```

**Note on `group_approvers`:** The `dependabot-core` gem's `PullRequestCreator::Gitlab` already
supports `group_ids` in `create_merge_request_level_rule` (line 244 of `gitlab.rb` in the gem).
The `group_approvers` key in the reviewers hash is already handled by the gem. This means group
owners from CODEOWNERS can be passed through without changes to dependabot-core.

#### `Dependabot::Options::Main`

Preserve the raw value (string or array) for downstream handling:

```ruby
# app/value_objects/dependabot/options/main.rb
def transform
  {
    # ... existing options ...
    reviewers: opts[:reviewers],
    approvers: opts[:approvers],
    # ...
  }
end
```

No changes needed here — the existing passthrough already works. The polymorphic handling
happens downstream in `Gitlab::MergeRequest::Creator` where the value type is checked.

### File Paths from Updated Dependencies

The files changed in a dependency update are available as `updated_dependency.updated_files`,
which is an `Array<Dependabot::DependencyFile>`. Each file provides:

- `name` — relative file path from directory (e.g., `Gemfile`, `Gemfile.lock`)
- `directory` — source directory (e.g., `/`)
- `path` — full path: `File.join(directory, name)` (e.g., `/Gemfile`)

These paths are matched against CODEOWNERS rules. For example, a Bundler update changing
`Gemfile` and `Gemfile.lock` would match a CODEOWNERS rule like `*.lock @lockfile-reviewers`.

### CODEOWNERS File Source

Dependabot-core performs a shallow `git clone --depth 1` of the entire repository into
`Rails.root/tmp/repo-contents/<project_name>` during the file fetching phase
(`Dependabot::Files::Fetcher`). This clone contains the full working tree at HEAD and persists
on disk throughout the entire update lifecycle — including MR creation — until cleanup in the
`ensure` block of `Update::Runner#call`.

The `CODEOWNERS` file is read directly from this local clone instead of making additional
GitLab API calls. This approach:

- **Avoids extra API calls** — no additional `file_contents` requests per update
- **Uses the correct branch** — the clone is already checked out on the configured branch
  from `dependabot.yml` (via `Dependabot::Source#branch`)
- **Is consistent** — reads the same repo state that dependabot-core uses for dependency analysis

GitLab defines three possible `CODEOWNERS` locations, checked in order:

1. `CODEOWNERS` (root)
2. `docs/CODEOWNERS`
3. `.gitlab/CODEOWNERS`

The resolver tries each location on the local filesystem and uses the first one found:

```ruby
# In Codeowners::Resolver
CODEOWNERS_PATHS = %w[
  CODEOWNERS
  docs/CODEOWNERS
  .gitlab/CODEOWNERS
].freeze

def read_codeowners
  CODEOWNERS_PATHS.each do |path|
    full_path = File.join(repo_contents_path, path)
    return File.read(full_path) if File.exist?(full_path)
  end

  log(:debug, "No CODEOWNERS file found in local repo clone")
  nil
end
```

#### Passing `repo_contents_path` to the Resolver

The `repo_contents_path` does not change during an update run and is already computed in
`Update::Base.set_environment!`. Rather than threading it as a parameter through
`Runner` → `CreateService` → `Creator`, it is stored in `RequestStore` — the same mechanism
already used for `update_run_id`, the GitLab client, milestones, and other job-scoped state.

```ruby
# app/services/dependabot/update/base.rb
def set_environment!(run_id, project_name)
  ENV["DEPENDABOT_JOB_ID"] = (run_id.presence || SecureRandom.uuid).to_s
  ENV["DEPENDABOT_REPO_CONTENTS_PATH"] = repo_path(project_name)
  RequestStore[:repo_contents_path] = repo_path(project_name)

  Experiments.register(:enable_beta_ecosystems, true)
end

def reset_environment!
  ENV["DEPENDABOT_JOB_ID"] = nil
  ENV["DEPENDABOT_REPO_CONTENTS_PATH"] = nil
  ENV["DEPENDABOT_JOB_PATH"] = nil
  RequestStore[:repo_contents_path] = nil

  Experiments.reset!
end
```

The resolver then reads it directly:

```ruby
# In Codeowners::Resolver
def repo_contents_path
  RequestStore[:repo_contents_path]
end
```

This avoids modifying the signatures of `CreateService` or `Creator` and follows the
existing pattern (e.g., `RequestStore[:update_run_id]` is set in the same method and
consumed by `ServiceMode::CreateService` without being passed through parameters).

## Data Flow

```
dependabot.yml
  reviewers: codeowners
  approvers:
    - jane_smith
       │
       ▼
Dependabot::Options::Main#transform
  { reviewers: "codeowners", approvers: ["jane_smith"] }
       │
       ▼
Gitlab::MergeRequest::Creator#reviewers
  config_entry[:reviewers] == "codeowners" →
    └── Codeowners::Resolver.call(updated_files:)
        │     ├── read_codeowners → read from local repo clone via RequestStore[:repo_contents_path]
        │     ├── Parser.new(content).parse → [Rule, Rule, ...]
        │     └── Matcher.new(rules, file_paths).resolve → ["@alice", "@backend-team/reviewers"]
        └── Codeowners::OwnerResolver.call(owners)
              → Result(reviewers: [42], group_reviewers: ["backend-team/reviewers"])

Gitlab::MergeRequest::Creator#approvers
  config_entry[:approvers] == ["jane_smith"] →
    └── UserFinder.find(["jane_smith"]) → [12]
       │
       ▼
mr_options = {
  reviewers: {
    reviewers: [42],                                 # from CODEOWNERS users
    approvers: [12],                                 # from explicit approvers list
    group_approvers: ["backend-team/reviewers"]      # from CODEOWNERS groups
  }
}
       │
       ▼
Dependabot::PullRequestCreator (dependabot-core gem)
  → GitLab API: create_merge_request(..., reviewer_ids: [99, 42])
  → GitLab API: create_merge_request_level_rule(..., group_ids: [...])
```

## Implementation Plan

### Phase 1: CODEOWNERS parsing and matching

1. **`Codeowners::Parser`** — Parse CODEOWNERS content into structured rules
   - Handle comments, blank lines, sections, patterns, owners, exclusions
   - Test with various CODEOWNERS files (simple, sectioned, with exclusions)

2. **`Codeowners::Matcher`** — Match file paths against rules
   - Implement `.gitignore`-style glob matching (use `File.fnmatch` with `FNM_PATHNAME | FNM_DOTMATCH`)
   - Handle section-scoped last-match-wins semantics
   - Handle exclusion patterns
   - Test with edge cases: wildcards, globstars, directory patterns, overlapping sections

### Phase 2: Integration with MR creation

3. **`Codeowners::Resolver`** — Read and resolve CODEOWNERS for a project
   - Read from local repo clone at the three standard locations
   - Return matched owner identifiers

4. **`Codeowners::OwnerResolver`** — Resolve owner identifiers to user/group IDs
   - Reuse `UserFinder` for individual users (already cached via `Rails.cache`, 1-week TTL)
   - New `Gitlab::GroupFinder` for groups — same `FinderBase` + `Rails.cache` pattern
   - Log warnings for unsupported `@@role` owners

5. **Schema + Options** — Update `reviewers`/`approvers` to accept polymorphic input
   - Update `configuration.schema.json` with `oneOf` for string `"codeowners"` or array
   - No changes needed to `Options::Main` — it already passes through the raw value

6. **`Gitlab::MergeRequest::Creator`** — Wire CODEOWNERS into reviewer resolution
   - Store `repo_contents_path` in `RequestStore` in `Update::Base.set_environment!`
   - Handle polymorphic `config_entry[:reviewers]` / `config_entry[:approvers]` values
   - Dispatch to CODEOWNERS resolution when value is `"codeowners"`

### Phase 3: Testing

7. **Unit tests** for `Parser`, `Matcher`, `OwnerResolver`, `GroupFinder`
8. **Integration tests** for `Resolver` with local repo fixture
9. **Service tests** for `Creator` with CODEOWNERS enabled

## Edge Cases

| Scenario                                              | Behavior                                                                                                                                                                       |
| ----------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| No CODEOWNERS file in repo clone                      | Log debug message, no reviewers/approvers from CODEOWNERS                                                                                                                      |
| CODEOWNERS file is empty                              | No reviewers/approvers from CODEOWNERS                                                                                                                                         |
| Updated files match no rules                          | No CODEOWNERS reviewers/approvers                                                                                                                                              |
| Owner user not found in GitLab                        | Log error (same as current `UserFinder` behavior), skip user                                                                                                                   |
| Owner group not accessible                            | Log warning, skip group                                                                                                                                                        |
| `@@role` owner in CODEOWNERS                          | Log warning, skip (cannot resolve project members by role)                                                                                                                     |
| CODEOWNERS file has syntax errors                     | Log error with details, fall back to explicit reviewers                                                                                                                        |
| Multiple sections match same file                     | Collect owners from all matching sections (per GitLab behavior)                                                                                                                |
| Exclusion pattern matches file                        | File excluded from that section's ownership rules                                                                                                                              |
| `reviewers: codeowners` with no GitLab Premium        | Works — we parse CODEOWNERS ourselves, not via GitLab's enforcement. Code Owners approval enforcement on protected branches requires Premium, but reviewer assignment does not |
| `repo_contents_path` not available (e.g. MR recreate) | Fall back to fetching via GitLab API (`gitlab.file_contents`) as a secondary strategy                                                                                          |

## Testing Strategy

### Unit tests

- `spec/value_objects/codeowners/parser_spec.rb` — Parsing various CODEOWNERS formats
- `spec/value_objects/codeowners/matcher_spec.rb` — Pattern matching against file paths
- `spec/services/codeowners/resolver_spec.rb` — End-to-end resolution with local repo fixture
- `spec/services/codeowners/owner_resolver_spec.rb` — Owner type categorization
- `spec/finders/gitlab/group_finder_spec.rb` — Group path resolution with caching

### Integration tests

- `spec/services/gitlab/merge_request/creator_spec.rb` — Verify CODEOWNERS integration in MR creation
- Test with `reviewers: codeowners`, `approvers: codeowners`, explicit lists, and combinations

### Fixtures

- Sample CODEOWNERS files in `spec/fixture/codeowners/`:
  - `simple.txt` — Basic rules without sections
  - `sectioned.txt` — Rules with required and optional sections
  - `complex.txt` — Wildcards, globstars, exclusions, groups, roles

## File Summary

| File                                                  | Type     | Description                                   |
| ----------------------------------------------------- | -------- | --------------------------------------------- |
| `app/value_objects/codeowners/parser.rb`              | New      | Parse CODEOWNERS file syntax                  |
| `app/value_objects/codeowners/matcher.rb`             | New      | Match file paths to CODEOWNERS rules          |
| `app/services/codeowners/resolver.rb`                 | New      | Read + parse + match orchestrator             |
| `app/services/codeowners/owner_resolver.rb`           | New      | Resolve @user/@group/@@role to IDs            |
| `app/finders/gitlab/group_finder.rb`                  | New      | Resolve group paths to IDs (cached 1 week)    |
| `app/services/gitlab/merge_request/creator.rb`        | Modified | Handle polymorphic reviewers/approvers values |
| `app/services/dependabot/update/base.rb`              | Modified | Store `repo_contents_path` in `RequestStore`  |
| `config/schemas/dependabot/configuration.schema.json` | Modified | `oneOf` for reviewers/approvers polymorphism  |
