# Configuration

## Configuration file location

There are several configuration options that affect final dependency update configuration.

By default, primary configuration should be placed in `.gitlab/dependabot.yml` file in the project repository.

It is possible to define local configuration file that will be used if no configuration file is found in project repository. This can be useful if you want to use same configuration for multiple projects sharing same directory structure and package managers.

See [configuration file](./environment.md#configuration-file) section for more details about configuration file locations.

## JSON schema

It is possible to use `json schema` to help validate configuration file. It is available at [dependabot-gitlab-schema](/dependabot-gitlab-schema.json).

## GitHub configuration

`dependabot-gitlab` strives to achieve parity with all upstream options of GitHub native implementations, so majority of options described in github documentation are valid. For full list of options, see:

- [GitHub documentation](https://docs.github.com/en/github/administering-a-repository/configuration-options-for-dependency-updates)

::: warning
Maintainer of this project does not actively follow the configuration changes in the upstream implementation. Please submit an [issue](https://gitlab.com/dependabot-gitlab/dependabot/-/issues/new) if you find any discrepancies or options that do not work.
:::

Additionally some of the existing options have enhanced or changed behavior. Some entirely new options specific to GitLab has been added as well.

## Support between modes

Following configuration options are currently supported based on deploy mode:

| option                              | service            | standalone         |
| ----------------------------------- | ------------------ | ------------------ |
| `package-ecosystem`                 | :white_check_mark: | :white_check_mark: |
| `directory`                         | :white_check_mark: | :white_check_mark: |
| `allow`                             | :white_check_mark: | :white_check_mark: |
| `ignore`                            | :white_check_mark: | :white_check_mark: |
| `assignees`                         | :white_check_mark: | :white_check_mark: |
| `reviewers`                         | :white_check_mark: | :white_check_mark: |
| `approvers`                         | :white_check_mark: | :white_check_mark: |
| `commit-message`                    | :white_check_mark: | :white_check_mark: |
| `insecure-external-code-execution`  | :white_check_mark: | :white_check_mark: |
| `labels`                            | :white_check_mark: | :white_check_mark: |
| `milestone`                         | :white_check_mark: | :white_check_mark: |
| `open-pull-requests-limit`          | :white_check_mark: | :white_check_mark: |
| `open-security-pull-requests-limit` | :white_check_mark: | :white_check_mark: |
| `pull-request-branch-name`          | :white_check_mark: | :white_check_mark: |
| `rebase-strategy`                   | :white_check_mark: | :white_check_mark: |
| `target-branch`                     | :white_check_mark: | :white_check_mark: |
| `vendor`                            | :white_check_mark: | :white_check_mark: |
| `versioning-strategy`               | :white_check_mark: | :white_check_mark: |
| `registries`                        | :white_check_mark: | :white_check_mark: |
| `fork`                              | :white_check_mark: | :white_check_mark: |
| `updater-options`                   | :white_check_mark: | :white_check_mark: |
| `auto-merge`                        | :white_check_mark: | :white_check_mark: |
| `auto-approve`                      | :white_check_mark: | :white_check_mark: |
| `unsubscribe-from-mr`               | :white_check_mark: | :white_check_mark: |
| `security-updates`                  | :white_check_mark: | :white_check_mark: |
| `vulnerability-alerts`              | :white_check_mark: | :white_check_mark: |
| `directories`                       | :white_check_mark: | :white_check_mark: |
| `cooldown`                          | :white_check_mark: | :white_check_mark: |
| `exclude-paths`                     | :white_check_mark: | :white_check_mark: |
| `schedule.*`                        | :white_check_mark: | :x:                |
| `groups`                            | :x:                | :x:                |
| `multi-ecosystem-groups`            | :x:                | :x:                |

## Ecosystems

::: warning
`nuget` ecosystem is not supported due to support being removed from `dependabot-omnibus` gem: <https://github.com/dependabot/dependabot-core/pull/12752>
:::

## Defaults

Some of the options have default values. Other options without a default value simply do not add additional desired effect.

```yaml
version: 2
registries: "default: none"
fork: "default: false"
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
    versioning-strategy: 'default: "auto"'
    rebase-strategy: 'default: "auto"'
    auto-merge: "default: false"
    auto-approve: "default: false"
    fork: "default: false"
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

## Top level options

### Fork

It is possible to update dependencies from a forked project and create merge requests back to target project in order to not expose CI environment variables to updated dependencies right away.

For this option to work, project must be a fork and option must be present on top level of configuration file:

```yaml
fork: true
```

### Registries

`dependabot-gitlab` supports registries just like the github native version: [configuring private registries](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#configuration-options-for-private-registries)

In order to pass sensitive credentials, `dependabot-gitlab` will fetch them from environment variables using pattern `${{ENV_VAR_NAME}}`.

```yaml
registries:
  dockerhub:
    type: docker-registry
    url: registry.hub.docker.com
    username: ${{PRIVATE_DOCKER_USERNAME}}
    password: ${{PRIVATE_DOCKER_PASSWORD}}
```

In the above example, environment variables `PRIVATE_DOCKER_USERNAME` and `PRIVATE_DOCKER_PASSWORD` will be used.

#### Gitlab maven package registry

To [authenticate](https://docs.gitlab.com/ee/user/packages/maven_repository/#authenticate-with-a-personal-access-token-in-maven) to Gitlab Package Registry, `SETTINGS__GITLAB_ACCESS_TOKEN` is used automatically if the configured gitlab host matches the host of maven package registry. Only `type` and `url` needs to be present in registry configuration.

If it is required to use packages from different project package registries, make sure that gitlab access token has access to these projects as well. If gitlab access token or project access token doesn't have access to project package registry, `dependabot-gitlab` will fail to authenticate and currently there is no workaround because it is not possible to explicitly pass access token to maven repositories hosted on gitlab.

```yaml
maven-gitlab:
  type: maven-repository
  url: gitlab.com/api/v4/projects/:project_id/packages/maven
```

- `project_id` - id number of project

#### Gitlab npm package registry

For npm gitlab registry to work, 2 entries have to be present in configuration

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

- `project_id` - id number of project
- `GITLAB_NPM_REGISTRY_TOKEN` - environment variable name with token injected within `dependabot-gitlab` container

#### Gitlab python package registry

```yaml
python-gitlab:
  type: python-index
  url: gitlab.com/api/v4/projects/:project_id/packages/pypi/simple
  username: :token_name
  password: ${{GITLAB_PYPI_TOKEN}}
  replaces-base: false
```

- `project_id` - id number of project
- `token_name` - name of created private access token
- `GITLAB_PYPI_TOKEN` - environment variable name with token injected within `dependabot-gitlab` container

Additionally, dependency file of whatever python tool is used, will have to define url with credentials in order for native
helpers to be able to authenticate.

Example with pipfile:

```txt
[[source]]
name = "gitlab"
url = "https://token_name:${GITLAB_PYPI_TOKEN}@gitlab.com/api/v4/projects/:project_id/packages/pypi/simple"
verify_ssl = true
```

#### Gitlab terraform registry

```yaml
terraform-gitlab:
  type: terraform-registry
  url: gitlab.com
  token: ${{GITLAB_TF_REGISTRY_TOKEN}}
```

- `GITLAB_TF_REGISTRY_TOKEN` - environment variable name with token injected within `dependabot-gitlab` container

### Common update options

Common options for all package ecosystems can be set under `update-options` key. These options will be applied to all entries under `updates` key. Specific entry options under `updates` key take precedence and will not be replaced by common options. See [Update options](#update-options) for more details on specific options.

```yaml
update-options:
  versioning-strategy: auto
  rebase-strategy: auto
  auto-merge: true
```

## Update options

Options under `updates` key are used to define dependency update configuration. Each entry in `updates` array is a separate configuration for a specific package ecosystems and directories. Following documentation describes options that differ from [GitHub Native Implementation](https://docs.github.com/en/github/administering-a-repository/configuration-options-for-dependency-updates).

```yaml
updates:
  - package-ecosystem: "npm"
    ...
```

### Name

::: warning
This option is only applicable in `standalone` mode.
:::

Name of the configuration entry. This option should be used if configuration entry contains `directories` key and is used for standalone mode to be able to find specific configuration entry.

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
When used in `standalone` mode, this key should be used in configuration entry containing `name` key.
:::

::: warning
When using glob pattern, all dependency files in all matched directories will be updated within the scope of a single update job. This can lead to long running jobs vs having explicitly defined directories.
:::

This option allows to define multiple locations for package manifest files.

```yaml
directories:
  - "/frontend"
  - "/backend"
  - "/admin"
  - "/lib-*"
```

### Schedule

#### Random schedule

If `time` value is not provided, random time value will be set. \
If `day` value is not provided for `weekly` interval, random day of the week will be set.

Additionally it is possible to provide `hours` interval that will set fixed hour range for random time setting:

```yaml
schedule:
  interval: daily
  hours: "9-17"
```

will set random hour between hours 9 and 17.

#### Interval types

Unlike [github native](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#scheduleinterval), `schedule.interval` supports 4 different interval types:

- `daily` - runs every day
- `weekday` - runs on weekdays, Mon-Fri
- `weekly` - runs once a week
- `monthly` - runs once a month

### Allow/ignore

Multiple global allow options will be combined. Following options will result in updating only direct production dependencies:

```yaml
allow:
  - dependency-type: direct
  - dependency-type: production
```

### Rebase-strategy

Rebase strategy supports 3 options:

- `auto` - automatically recreate MR's with conflicts. Any manual changes will be overridden
- `all` - automatically rebase all existing outdated MR's or recreate MR's with conflicts
- `none` - do not perform automatic rebase or recreate

```yaml
rebase-strategy: auto
```

or if approval option is used:

```yaml
rebase-strategy:
  strategy: auto
  on-approval: false
```

#### Rebase on mr approval

It is possible to trigger automatic rebase/recreate of merge request when it is approved. If `strategy` is omitted, it is set to `auto` by default.
Approval option is limited only to rebase, it will not recreate merge request if it has conflicts because it can lead to unwanted loss of local changes.

```yaml
rebase-strategy:
  on-approval: true
```

#### Rebase with assignee

It is possible to configure auto rebase/recreate of merge request only when it has a specific assignee.

This allows to create a workflow where by default merge requests are assigned to a specific user
(for example owner of the gitlab access token used by the app) and as soon
as another user takes over ownership, dependabot stops updating merge request automatically.

```yaml
rebase-strategy:
  with-assignee: dependabot
```

- `with-assignee` - assignee username

#### Rebase on failed pipeline

It is possible to trigger automatic rebase of a merge request when its last pipeline has a failed status. This is useful for flaky pipelines or pipelines that depend on external services that may have been temporarily unavailable.

When enabled and a dependency update run finds an existing merge request with a failed pipeline and no merge conflicts, it will trigger a rebase via the GitLab API. If the merge request has conflicts, the configured `strategy` takes precedence.

```yaml
rebase-strategy:
  on-failed-pipeline: true
```

### Automatic merge

Automatically accept merge request and set it to merge when pipeline succeeds. In order for this function to work, following criteria must be met:

- pipelines for merge requests must be enabled in case of merge based on successful pipeline status
- user must be able to merge
- merge request must be approved if approvals are required

```yaml
auto-merge: true
```

#### Merge train

In order to support [merge trains](https://docs.gitlab.com/ee/ci/pipelines/merge_trains.html) it is possible to set `auto-merge` to `merge-train` value. This will automatically add merge request to merge train queue instead of merging it immediately. This option requires [merge trains](https://docs.gitlab.com/ee/ci/pipelines/merge_trains.html#enable-merge-trains) feature to be enabled in project settings.

```yaml
auto-merge:
  merge-train: true
```

#### Squash

Because gitlab does not automatically set squash option to `true` for merge requests when squashing is required in project settings, it has to be set manually in order to avoid error `This project requires squashing commits when merge requests are accepted. Try again.` when performing auto merging.

```yaml
auto-merge:
  squash: true
```

#### Delay

In `standalone` mode or if application is not integrated with webhooks, auto merging is performed by setting merge request to merge once pipeline succeeds. This often leads to `Method not allowed` error if pipeline has not yet started. To avoid this, it is possible to set delay in seconds before merge request is set to merge.

```yaml
auto-merge:
  delay: 10
```

#### Allow/ignore

`auto-merge` key can be configured with optional `allow` or `ignore` rules that function same way as global [allow](https://docs.github.com/en/code-security/dependabot/dependabot-version-updates/configuration-options-for-the-dependabot.yml-file#allow) and [ignore](https://docs.github.com/en/code-security/supply-chain-security/keeping-your-dependencies-updated-automatically/configuration-options-for-dependency-updates#ignore) rules combined. Both `allow` and `ignore` support `dependency-name`, `versions`, `update-types` and `dependency-type` parameters.\
If only `ignore` parameter is set, it is implied that all other dependencies are allowed to be automatically merged.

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

Set merge request [reviewers](https://docs.gitlab.com/ee/user/project/merge_requests/getting_started.html#reviewer) and [approvers](https://docs.gitlab.com/ee/user/project/merge_requests/approvals/) using a list of GitLab usernames. Reviewers are assigned to the merge request directly, while approvers create an optional approval rule.

```yaml
reviewers:
  - john_smith
approvers:
  - jane_smith
```

Users must be defined using GitLab `username`. Any other identifiers like email handle or full name are not supported.

#### Codeowners

Instead of an explicit list, either key can be set to `codeowners` to automatically resolve users from the repository's [CODEOWNERS](https://docs.gitlab.com/user/project/codeowners/) file based on the files changed in the update. The two keys are independent — you can use CODEOWNERS for one while keeping an explicit list for the other.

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

The `CODEOWNERS` file is looked up in `CODEOWNERS`, `docs/CODEOWNERS`, and `.gitlab/CODEOWNERS` (first found is used). Updated files are matched against ownership rules and matched owners are resolved as follows:

- **Individual users** (`@username`) — resolved to GitLab user IDs and assigned as reviewers or approvers depending on which key is set to `codeowners`
- **Groups** (`@group/subgroup`) — resolved to GitLab group IDs and added as group approvers on the merge request approval rule. Groups are only applied when `approvers: codeowners` is set; when only `reviewers: codeowners` is used, groups from the `CODEOWNERS` file are ignored since the GitLab API does not support assigning groups as reviewers
- **Roles** (`@@maintainer`, `@@developer`) — not supported, skipped with a warning

GitLab's native [Code Owners](https://docs.gitlab.com/user/project/codeowners/) approval enforcement requires a Premium or Ultimate subscription. However, `dependabot-gitlab` parses the `CODEOWNERS` file independently, so reviewer and approver assignment based on code ownership works on any GitLab tier.

### Automatic approval

Automatically approve dependency update merge request. Bot user must be able to approve merge requests and option preventing merge request author from approving their own merge request must be disabled.

```yaml
auto-approve: true
```

### Commit message

It is possible to add custom git trailers to commit messages. For example to include commits in Gitlab built in [changelog](https://docs.gitlab.com/ee/api/repositories.html#add-changelog-data-to-a-changelog-file) generation functionality. Multiple git trailers can be added as array of key value pairs.

```yaml
commit-message:
  trailers:
    - changelog: "dependency"
    - approved-by: "someone"
```

#### Security commit trailers

It is possible to pass different changelog trailers for security merge requests.

```yaml
commit-message:
  trailers-security:
    - changelog: "security"
```

#### Development dependency commit trailers

Similar to development dependency commit message prefix, it is possible to pass different commit trailers to development dependencies.

```yaml
commit-message:
  trailers-development:
    - changelog: "development-dependencies"
```

### Author details

By default, commits made by Dependabot will be using the author details of the user tied to the auth token. This can be overriden by specifying details in the `author-details` key.

```yaml
author-details:
  name: "Dependabot"
  email: "dependabot@example.com"
```

### Updater options

It is possible to pass custom options to internal `dependabot-core` classes. Hash defined under `updater-options` is passed to following classes:

- [file_parsers](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/file_parsers)
- [file_updaters](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/file_updaters)
- [update_checkers](https://github.com/dependabot/dependabot-core/tree/main/common/lib/dependabot/update_checkers)

This option require knowledge of inner workings of `dependabot-core`, use at your own risk as input is not validated and can lead to failures.

```yaml
updater-options:
  goprivate: "custom-value"
```

### Security updates

Security updates are enabled by default. It is possible to disable security update merge requests via `security-updates` key.

```yaml
security-updates:
  enabled: false
```

This will disable lookup of security vulnerabilities in the database and treat any update as a regular update.

### Vulnerability alerts

[vulnerability alerts](../features/security-updates.md#vulnerability-alerts) are configured via `vulnerability-alerts` key.
In addition to enabling and disabling the feature, optional assignees can be configured as well as issue confidentiality.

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

It is possible to limit maximum branch name length using option `max-length` under `pull-request-branch-name` key.

```yaml
pull-request-branch-name:
  max-length: 40
```

### Open pull requests limits

Options `open-pull-requests-limit` and `open-security-pull-requests-limit` sets the maximum limit of respective open merge requests. There are 3 types of values that are accepted:

- `-1` disables the limit, no maximum amount of open merge requests
- `0` disables mr creation
- `positive value` sets the maximum amount of open merge requests

### MR notifications

By default, user tied to api token used by application, will be subscribed to all notifications in created dependency update merge request. This behavior can be changed by `unsubscribe-from-mr` option:

```yaml
unsubscribe-from-mr: false
```
