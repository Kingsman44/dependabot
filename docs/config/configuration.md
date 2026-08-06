# Configuration

## Configuration file location

Place the primary configuration file at `.gitlab/dependabot.yml` in the project repository.

You can also define a [local fallback configuration](./local-configuration.md) for projects without a repository file.
This is useful when multiple projects use the same directory structure and package ecosystems. See
[Configuration file environment variables](./environment.md#configuration-file) for all supported locations.

## JSON Schema

Use the [dependabot-gitlab JSON Schema](/dependabot-gitlab-schema.json) to validate configuration files in an editor or
CI pipeline.

## GitHub configuration compatibility

`dependabot-gitlab` aims to support the options from GitHub's native Dependabot implementation. See the
[GitHub configuration reference](https://docs.github.com/en/github/administering-a-repository/configuration-options-for-dependency-updates)
for the upstream options.

::: warning
Upstream configuration can change before this project adds support. If an option behaves differently or does not work,
submit an [issue](https://gitlab.com/dependabot-gitlab/dependabot/-/issues/new).
:::

The sections below document options that are new or behave differently in `dependabot-gitlab`.

## Support by operating mode

The following table shows which options are supported in service and standalone modes:

| Option                                | Service mode       | Standalone mode    |
| ------------------------------------- | ------------------ | ------------------ |
| `package-ecosystem`                   | :white_check_mark: | :white_check_mark: |
| `directory`                           | :white_check_mark: | :white_check_mark: |
| `allow`                               | :white_check_mark: | :white_check_mark: |
| `ignore`                              | :white_check_mark: | :white_check_mark: |
| `assignees`                           | :white_check_mark: | :white_check_mark: |
| `reviewers`                           | :white_check_mark: | :white_check_mark: |
| `approvers`                           | :white_check_mark: | :white_check_mark: |
| `commit-message`                      | :white_check_mark: | :white_check_mark: |
| `insecure-external-code-execution`    | :white_check_mark: | :white_check_mark: |
| `labels`                              | :white_check_mark: | :white_check_mark: |
| `milestone`                           | :white_check_mark: | :white_check_mark: |
| `open-pull-requests-limit`            | :white_check_mark: | :white_check_mark: |
| `open-security-pull-requests-limit`   | :white_check_mark: | :white_check_mark: |
| `fail-on-pull-request-limit-reached`  | :white_check_mark: | :white_check_mark: |
| `pull-request-branch-name`            | :white_check_mark: | :white_check_mark: |
| `rebase-strategy`                     | :white_check_mark: | :white_check_mark: |
| `target-branch`                       | :white_check_mark: | :white_check_mark: |
| `vendor`                              | :white_check_mark: | :white_check_mark: |
| `versioning-strategy`                 | :white_check_mark: | :white_check_mark: |
| `registries`                          | :white_check_mark: | :white_check_mark: |
| `updater-options`                     | :white_check_mark: | :white_check_mark: |
| `auto-merge`                          | :white_check_mark: | :white_check_mark: |
| `auto-approve`                        | :white_check_mark: | :white_check_mark: |
| `unsubscribe-from-mr`                 | :white_check_mark: | :white_check_mark: |
| `security-updates`                    | :white_check_mark: | :white_check_mark: |
| `vulnerability-alerts`                | :white_check_mark: | :white_check_mark: |
| `directories`                         | :white_check_mark: | :white_check_mark: |
| `cooldown`                            | :white_check_mark: | :white_check_mark: |
| `exclude-paths`                       | :white_check_mark: | :white_check_mark: |
| `groups`                              | :white_check_mark: | :white_check_mark: |
| `schedule.*`                          | :white_check_mark: | :x:                |
| `multi-ecosystem-groups`              | :x:                | :x:                |

## Defaults

The following example summarizes required options and default values. Options marked `default: none` have no effect
until you configure them.

```yaml
version: 2
registries: "default: none"
update-options: "default: none"
updates:
  - package-ecosystem: "required"
    directory: "required"
    schedule:
      interval: "required"
      day: 'default: "random day"' # for weekly updates
      time: 'default: "random time"'
      timezone: 'default: "server timezone"'
      hours: 'default: "00-24"' # for random time
    pull-request-branch-name:
      separator: 'default: "-"'
      prefix: 'default: "dependabot"'
      max-length: 40
    allow:
      - dependency-type: 'default: "direct"'
    open-pull-requests-limit: "default: 5"
    open-security-pull-requests-limit: "default: 10"
    fail-on-pull-request-limit-reached: "default: false"
    versioning-strategy: 'default: "auto"'
    rebase-strategy: 'default: "auto"'
    auto-merge: "default: false"
    auto-approve: "default: false"
    vendor: "default: false"
    insecure-external-code-execution: "default: false"
    registries: 'default: "*"'
    labels: "default: none"
    commit-message: "default: none"
    author-details: "default: none"
    milestone: "default: none"
    ignore: "default: none"
    assignees: "default: none"
    reviewers: "default: none"
    approvers: "default: none"
    updater-options: "default: none"
    security-updates: "default: true"
    vulnerability-alerts: "default: enabled: true, confidential: true"
    unsubscribe-from-mr: "default: false"
    cooldown: "default: none"
```

## Top-level options

### Registries

`dependabot-gitlab` supports the same private registry configuration as GitHub's native implementation. See
[Configuring private registries](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#configuration-options-for-private-registries).

Reference sensitive credentials through environment variables with the `${{ENV_VAR_NAME}}` pattern.

```yaml
registries:
  dockerhub:
    type: docker-registry
    url: registry.hub.docker.com
    username: ${{PRIVATE_DOCKER_USERNAME}}
    password: ${{PRIVATE_DOCKER_PASSWORD}}
```

This example reads the username and password from `PRIVATE_DOCKER_USERNAME` and `PRIVATE_DOCKER_PASSWORD`.

#### GitLab Maven Package Registry

When the configured GitLab host matches the Maven registry host, `dependabot-gitlab` automatically authenticates with
`SETTINGS__GITLAB_ACCESS_TOKEN`. The registry configuration needs only `type` and `url`. See GitLab's
[Maven authentication documentation](https://docs.gitlab.com/ee/user/packages/maven_repository/#authenticate-with-a-personal-access-token-in-maven).

To use registries from other projects, ensure that the GitLab access token can access those projects. Authentication
fails when neither the global token nor the project access token can access the registry. There is currently no
workaround because Maven repositories hosted on GitLab do not accept an explicitly configured access token.

```yaml
maven-gitlab:
  type: maven-repository
  url: gitlab.com/api/v4/projects/:project_id/packages/maven
```

- `project_id` — GitLab project ID

#### GitLab npm Package Registry

Configure both the project and instance registry endpoints:

```yaml
npm-gitlab:
  type: npm-registry
  url: gitlab.com/api/v4/projects/:project_id/packages/npm
  token: ${{GITLAB_NPM_REGISTRY_TOKEN}}
npm-gitlab-instance:
  type: npm-registry
  url: gitlab.com/api/v4/packages/npm
  token: ${{GITLAB_NPM_REGISTRY_TOKEN}}
```

- `project_id` — GitLab project ID
- `GITLAB_NPM_REGISTRY_TOKEN` — environment variable containing the token passed to the `dependabot-gitlab` container

#### GitLab PyPI Package Registry

```yaml
python-gitlab:
  type: python-index
  url: gitlab.com/api/v4/projects/:project_id/packages/pypi/simple
  username: :token_name
  password: ${{GITLAB_PYPI_TOKEN}}
  replaces-base: false
```

- `project_id` — GitLab project ID
- `token_name` — name of the private access token
- `GITLAB_PYPI_TOKEN` — environment variable containing the token passed to the `dependabot-gitlab` container

The dependency file for your Python package manager must also define a credentialed URL so that dependabot-core's native
helpers can authenticate.

Example `Pipfile` source:

```txt
[[source]]
name = "gitlab"
url = "https://token_name:${GITLAB_PYPI_TOKEN}@gitlab.com/api/v4/projects/:project_id/packages/pypi/simple"
verify_ssl = true
```

#### GitLab Terraform Module Registry

```yaml
terraform-gitlab:
  type: terraform-registry
  url: gitlab.com
  token: ${{GITLAB_TF_REGISTRY_TOKEN}}
```

- `GITLAB_TF_REGISTRY_TOKEN` — environment variable containing the token passed to the `dependabot-gitlab` container

### Common update options

Set options shared by all package ecosystems under `update-options`. The application applies them to every entry in
`updates`, while values defined directly on an update entry take precedence. See [Update options](#update-options).

```yaml
update-options:
  versioning-strategy: auto
  rebase-strategy: auto
  auto-merge: true
```

## Update options

The `updates` array defines dependency update jobs. Each entry configures one package ecosystem and one or more
directories. The sections below describe behavior that differs from
[GitHub's native implementation](https://docs.github.com/en/github/administering-a-repository/configuration-options-for-dependency-updates).

```yaml
updates:
  - package-ecosystem: "npm"
    ...
```

### Name

::: warning
This option is only applicable in `standalone` mode.
:::

Set `name` when a standalone configuration entry uses `directories`. The name lets standalone commands select the
correct entry.

```yaml
updates:
  - name: "frontend"
    package-ecosystem: "npm"
    directories:
      - "/frontend"
      - "/js-service"
```

### Directories

::: info
In standalone mode, add `name` to entries that use `directories` so commands can select the correct entry. When
`--directory` specifies one directory, the first matching configuration entry is used.
:::

::: warning
A glob pattern processes every dependency file in every matching directory within one update job. Explicit directory
entries can produce shorter-running jobs.
:::

Use `directories` to define multiple package manifest locations in one update entry.

```yaml
directories:
  - "/frontend"
  - "/backend"
  - "/admin"
  - "/lib-*"
```

### Schedule

#### Random schedule

When `time` is omitted, the application chooses a random time. For a `weekly` interval, it also chooses a random day
when `day` is omitted.

Set `hours` to limit the random time to a fixed range:

```yaml
schedule:
  interval: daily
  hours: "9-17"
```

This example chooses a random hour between 09:00 and 17:00.

#### Interval types

Unlike [GitHub's native configuration](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#scheduleinterval),
`schedule.interval` supports four interval values:

- `daily` — every day
- `weekday` — Monday through Friday
- `weekly` — once a week
- `monthly` — once a month

### Allow/ignore

Multiple global `allow` rules are combined. This example updates only direct production dependencies:

```yaml
allow:
  - dependency-type: direct
  - dependency-type: production
```

### `rebase-strategy`

The rebase strategy supports three values:

- `auto` — recreate MRs that have conflicts; this overwrites manual changes
- `all` — rebase every outdated MR and recreate MRs that have conflicts
- `none` — do not rebase or recreate MRs automatically

```yaml
rebase-strategy: auto
```

To configure approval-based rebasing, use the expanded form:

```yaml
rebase-strategy:
  strategy: auto
  on-approval: false
```

#### Rebase on MR approval

Set `on-approval` to rebase a merge request automatically when it is approved. When `strategy` is omitted, it defaults
to `auto`.

Approval triggers only a rebase. It does not recreate a conflicting merge request because recreation could discard
manual changes.

```yaml
rebase-strategy:
  on-approval: true
```

#### Rebase with assignee

Use `with-assignee` to rebase or recreate a merge request only while it has a specific assignee.

For example, assign new merge requests to the GitLab access token owner. When another user takes ownership,
`dependabot-gitlab` stops updating the merge request automatically.

```yaml
rebase-strategy:
  with-assignee: dependabot
```

- `with-assignee` — GitLab username of the required assignee

#### Rebase on failed pipeline

Set `on-failed-pipeline` to rebase a merge request automatically when its latest pipeline has failed. This can recover
from flaky pipelines or temporary failures in external services.

When an update finds an existing merge request with a failed pipeline and no conflicts, it triggers a rebase through
the GitLab API. If the merge request has conflicts, the configured `strategy` takes precedence.

```yaml
rebase-strategy:
  on-failed-pipeline: true
```

### Automatic merge

Enable `auto-merge` to accept a merge request automatically after its pipeline succeeds. The following requirements
must be met:

- Merge request pipelines are enabled.
- The GitLab access token owner can merge.
- The merge request has every required approval.

```yaml
auto-merge: true
```

#### Merge train

To use [merge trains](https://docs.gitlab.com/ee/ci/pipelines/merge_trains.html), enable `merge-train` under
`auto-merge`. The application adds the merge request to the merge train instead of merging it immediately. The project
must have the [merge trains feature enabled](https://docs.gitlab.com/ee/ci/pipelines/merge_trains.html#enable-merge-trains).

```yaml
auto-merge:
  merge-train: true
```

#### Squash

When project settings require squashing, GitLab does not automatically enable it on merge requests. Set `squash` to
`true` to prevent the error `This project requires squashing commits when merge requests are accepted. Try again.`

```yaml
auto-merge:
  squash: true
```

#### Delay

In standalone mode, or in service mode without webhooks, automatic merging asks GitLab to merge after the pipeline
succeeds. GitLab can return `Method not allowed` when the pipeline has not started. Set `delay` to wait a specified
number of seconds before enabling automatic merge.

```yaml
auto-merge:
  delay: 10
```

#### Allow/ignore

Configure optional `allow` and `ignore` rules under `auto-merge`. They work like the global
[`allow`](https://docs.github.com/en/code-security/dependabot/dependabot-version-updates/configuration-options-for-the-dependabot.yml-file#allow)
and [`ignore`](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#ignore)
rules and support `dependency-name`, `versions`, `update-types`, and `dependency-type`.

When only `ignore` is present, every dependency not matched by an ignore rule can be merged automatically.

```yaml
auto-merge:
  allow:
    # automatically merge only minor version lodash updates
    - dependency-name: "lodash"
      update-types: ["version-update:semver-minor"]
  ignore:
    # do not merge automatically all aws-sdk major version updates
    - dependency-name: aws-sdk
      update-types: ["version-update:semver-major"]
```

### Reviewers and approvers

Set merge request
[reviewers](https://docs.gitlab.com/ee/user/project/merge_requests/getting_started.html#reviewer) and
[approvers](https://docs.gitlab.com/ee/user/project/merge_requests/approvals/) with a list of GitLab usernames.
Reviewers are assigned directly to the merge request, while approvers create an optional approval rule.

```yaml
reviewers:
  - john_smith
approvers:
  - jane_smith
```

Specify users by GitLab `username`. Email addresses and full names are not supported.

#### CODEOWNERS

Set either key to `codeowners` to resolve users from the repository's
[CODEOWNERS](https://docs.gitlab.com/user/project/codeowners/) file based on the files changed by the update. The keys
are independent: one can use CODEOWNERS while the other retains an explicit list.

```yaml
# resolve reviewers from CODEOWNERS, explicit approvers
reviewers: codeowners
approvers:
  - jane_smith
```

```yaml
# both from CODEOWNERS
reviewers: codeowners
approvers: codeowners
```

The application uses the first file found at `CODEOWNERS`, `docs/CODEOWNERS`, or `.gitlab/CODEOWNERS`. It matches the
updated files against ownership rules and resolves owners as follows:

- **Individual users** (`@username`) — assigned as reviewers or approvers according to the key set to `codeowners`
- **Groups** (`@group/subgroup`) — added to the merge request approval rule when `approvers: codeowners` is set; groups
  are ignored for `reviewers: codeowners` because the GitLab API cannot assign groups as reviewers
- **Roles** (`@@maintainer`, `@@developer`) — skipped with a warning because roles are not supported

GitLab's native [Code Owners](https://docs.gitlab.com/user/project/codeowners/) approval enforcement requires a
Premium or Ultimate subscription. However, `dependabot-gitlab` parses `CODEOWNERS` independently, so code-based reviewer
and approver assignment works on every GitLab tier.

### Automatic approval

Enable `auto-approve` to approve dependency update merge requests automatically. The bot user must have permission to
approve, and the project must allow merge request authors to approve their own merge requests.

```yaml
auto-approve: true
```

### Commit message

Add custom Git trailers to commit messages with an array of key-value pairs. For example, trailers can include updates
in GitLab's built-in [changelog generation](https://docs.gitlab.com/ee/api/repositories.html#add-changelog-data-to-a-changelog-file).

```yaml
commit-message:
  trailers:
    - changelog: "dependency"
    - approved-by: "someone"
```

#### Security commit trailers

Use `trailers-security` to add different trailers to security update merge requests.

```yaml
commit-message:
  trailers-security:
    - changelog: "security"
```

#### Development dependency commit trailers

Use `trailers-development` to add different trailers to development dependency updates.

```yaml
commit-message:
  trailers-development:
    - changelog: "development-dependencies"
```

### Author details

By default, commits use the author details of the GitLab access token owner. Override them with `author-details`.

```yaml
author-details:
  name: "Dependabot"
  email: "dependabot@example.com"
```

### Updater options

Use `updater-options` to pass a custom option hash to these internal dependabot-core classes:

- [file_parsers](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/file_parsers)
- [file_updaters](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/file_updaters)
- [update_checkers](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/update_checkers)

This option requires knowledge of dependabot-core internals. The input is not validated and can cause update failures.

```yaml
updater-options:
  goprivate: "custom-value"
```

### Security updates

Security update merge requests are enabled by default. Set `security-updates` to `false` to disable them.

```yaml
security-updates: false
```

This disables vulnerability lookups in the database and treats every update as a regular version update.

### Vulnerability alerts

Configure [vulnerability alerts](../features/security-updates.md#vulnerability-alerts) with `vulnerability-alerts`.
The option controls whether alerts are enabled, which users are assigned, and whether issues are confidential.

```yaml
version: 2
updates:
  - package-ecosystem: ...
    vulnerability-alerts:
      enabled: true
      confidential: true
      assignees:
        - john_doe
```

### Max branch name length

Set `pull-request-branch-name.max-length` to limit the maximum branch name length.

```yaml
pull-request-branch-name:
  max-length: 40
```

### Open pull request limits

`open-pull-requests-limit` and `open-security-pull-requests-limit` set the maximum number of open merge requests. Each
option accepts these values:

- `-1` — allow an unlimited number of open merge requests
- `0` — disable merge request creation
- Any positive integer — set the maximum number of open merge requests

#### Failing update run

By default update run is not considered failed if limit is reached and is only recorded as warning.

It is possible to mark run as failed when limit is reached by setting option `fail-on-pull-request-limit-reached` to `true`.

### MR notifications

By default, the GitLab access token owner is subscribed to notifications for every dependency update merge request. Set
`unsubscribe-from-mr` to change this behavior:

```yaml
unsubscribe-from-mr: false
```
