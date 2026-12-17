# Environment variables

Use these environment variables to configure the application. A dash (—) in the **Default** column means that no
default is provided.

## Concurrency

::: warning
These settings do not apply to standalone mode.
:::

| Variable | Description | Default |
| --- | --- | --- |
| `GOOD_JOB_MAX_THREADS` | Maximum number of [GoodJob](https://github.com/bensheldon/good_job) worker threads. Threads are distributed dynamically across the `high`, `default`, and `low` priority queues. | `10` |
| `RAILS_MAX_THREADS` | Maximum number of [Puma](https://github.com/puma/puma#thread-pool) threads for the web container. | `5` |
| `RAILS_MIN_THREADS` | Minimum number of Puma threads for the web container. | Same as `RAILS_MAX_THREADS` |

## Databases

::: warning
These settings do not apply to standalone mode.
:::

### PostgreSQL

| Variable | Description | Default |
| --- | --- | --- |
| `DB_HOST` | PostgreSQL hostname. | — |
| `DB_PORT` | PostgreSQL port. | `5432` |
| `DB_USERNAME` | PostgreSQL username. | — |
| `DB_PASSWORD` | PostgreSQL password. | — |
| `DB_NAME` | Primary database name. | — |
| `DB_CACHE_NAME` | Cache database name. | — |

## Application

| Variable | Description | Default |
| --- | --- | --- |
| `SECRET_KEY_BASE` | Key used to encrypt stored credentials. See the [Rails documentation](https://apidock.com/rails/v6.0.0/Rails/Application/secret_key_base). | — |
| `SETTINGS__LOG_LEVEL` | Logging level: `debug`, `info`, `warn`, or `error`. | `info` |
| `SETTINGS__LOG_COLOR` | Enable colorized log output. | `false` |
| `SETTINGS__DRY_RUN` | Check for dependency updates without applying changes. | `false` |
| `SETTINGS__MERGE_REQUEST_TIMEOUT` | Maximum time in seconds to wait for dependency or dependency group merge request creation or updates before timing out. Must be a positive integer. | `90` |
| `SETTINGS__COMMANDS_PREFIX` | Bot name and prefix for merge request comment commands. | `$dependabot` |
| `SETTINGS__ANONYMOUS_ACCESS` | Allow unauthenticated access to the Projects page and API resources. | `true` |
| `SETTINGS__FORCE_SSL` | Require all application access to use SSL. | `false` |
| `SETTINGS__UI_LOGIN_RATE_LIMIT` | Maximum number of login attempts per minute. | `10` |
| `SETTINGS__UI_PROJECTS_PER_PAGE` | Number of projects shown on each Projects page. | `10` |

### Access

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__GITLAB_URL` | URL of the GitLab instance. | `https://gitlab.com` |
| `SETTINGS__GITLAB_ACCESS_TOKEN` | [GitLab personal access token](https://docs.gitlab.com/ee/user/profile/personal_access_tokens.html) with the `api` scope. | — |
| `SETTINGS__GITHUB_ACCESS_TOKEN` | [GitHub personal access token](https://docs.github.com/en/github/authenticating-to-github/creating-a-personal-access-token) with repository read access. Without a token, API rate limits can interrupt changelog and release-note retrieval from GitHub. | — |

### GitLab API

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__GITLAB_API_MAX_RETRY` | Maximum number of retries for each GitLab API request. | `3` |
| `SETTINGS__GITLAB_API_MAX_RETRY_INTERVAL` | Interval in seconds between GitLab API retries. | `1` |

### Webhooks

::: warning
These settings do not apply to standalone mode.
:::

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__DEPENDABOT_URL` | Externally reachable application URL used when creating project webhooks, such as `https://dependabot-gitlab.com`. | — |
| `SETTINGS__CREATE_PROJECT_HOOK` | Create project webhooks automatically. Disable this when the GitLab access token owner does not have the Maintainer role. | `true` |
| `SETTINGS__GITLAB_AUTH_TOKEN` | Optional secret used to authenticate GitLab webhooks. When omitted, the application ignores any secret supplied by GitLab. | — |

### Configuration file

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__CONFIG_BASE_FILENAME` | Base configuration file merged with each project-specific `dependabot.yml`. See [Common configuration](./common-configuration.md). | — |
| `SETTINGS__CONFIG_FILENAME` | Configuration file path in each project repository. | `.gitlab/dependabot.yml` |
| `SETTINGS__CONFIG_BRANCH` | Branch from which to read `dependabot.yml`. This does not change the branch that contains manifests or receives merge requests; use [`target-branch`](https://docs.github.com/en/code-security/dependabot/dependabot-version-updates/configuration-options-for-the-dependabot.yml-file#target-branch) for that behavior. | Repository default branch |
| `SETTINGS__CONFIG_LOCAL_FILENAME` | Local fallback file used when a project repository has no configuration file. | — |

::: warning
The local fallback applies to every project without a repository configuration. Projects with different package
ecosystems or directory structures may therefore require separate project-specific files.
:::

### Service mode

::: warning
These settings do not apply to standalone mode.
:::

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__UPDATE_RETRY` | Number of retries for a dependency update job. Set to `false` to disable retries. | `2` |
| `SETTINGS__EXPIRE_RUN_DATA` | Retention period, in seconds, for persisted update run logs. | One month |
| `SETTINGS__UPDATER_TEMPLATE_PATH` | Updater container template path. Helm sets it automatically; Docker Compose uses `docker-compose.yml` in the application root. | Deployment-specific |
| `SETTINGS__DELETE_UPDATER_CONTAINER` | Remove the updater container after the dependency update finishes. | `true` |
| `SETTINGS__UPDATER_CONTAINER_STARTUP_TIMEOUT` | Time in seconds before a Kubernetes updater pod that has not started is considered failed. | `180` |
| `SETTINGS__UPDATER_CONTAINER_RUN_TIMEOUT` | Maximum updater job runtime in seconds; passed to the updater for all runs and enforced by Kubernetes for OIDC-authenticated runs. | `2700` |
| `SETTINGS__REGISTRY_AUTH_PROFILES` | JSON object of administrator-owned OIDC registry profiles, including exchange `provider` (currently `jfrog`), worker `token_file` path, provider-specific settings, project and registry allowlists, maximum token lifetime, and safety margin. See [OIDC workload identity authentication](./configuration.md#oidc-workload-identity-authentication-for-registries). | `{}` |
| `SETTINGS__DEPLOY_MODE` | Container backend: `compose` or `k8s`. | — |
| `SETTINGS__UPDATER_IMAGE_PATTERN` | Ecosystem-specific image pattern containing the `%<package_ecosystem>s` placeholder. | `andrcuns/dependabot-gitlab-%<package_ecosystem>s:<application version>` |
| `SETTINGS__INTERNAL_API_URL` | Web server URL used internally by updater containers. | `http://localhost:3000` |
| `SETTINGS__COMPOSE_UPDATER_ALWAYS_PULL` | Always pull the updater image before an update when the credential proxy is disabled. Applies only to the `compose` backend. | `false` |

Supported values for `%<package_ecosystem>s` are:

```text
bundler, npm, bun, conda, gomod, pip, docker, composer, pub, cargo, maven, gradle, nuget, mix, terraform,
elm, gitsubmodule, swift, devcontainers, docker-compose, dotnet-sdk, uv, helm, bazel, julia, nix, opentofu,
pre-commit, rust-toolchain, vcpkg, apm, sbt
```

### Project registration

::: warning
These settings do not apply to standalone mode.
:::

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__PROJECT_REGISTRATION` | Registration mode. `manual` disables scheduled registration but keeps the system hook endpoint available. `automatic` scans projects in which the GitLab access token owner has at least the Developer role and registers those containing `dependabot.yml`. | `manual` |
| `SETTINGS__PROJECT_REGISTRATION_CRON` | Cron expression for the automatic registration job. | `0 6 * * *` |
| `SETTINGS__PROJECT_REGISTRATION_ALLOW_PATTERN` | Regular expression for project paths allowed by automatic registration and system hooks. | — |
| `SETTINGS__PROJECT_REGISTRATION_IGNORE_PATTERN` | Regular expression for project paths excluded from automatic registration. This takes precedence over the allow pattern. | — |

### Metrics

::: warning
This setting does not apply to standalone mode.
:::

| Variable | Description | Default |
| --- | --- | --- |
| `SETTINGS__METRICS` | Enable the `/metrics` endpoint for Prometheus-compatible metrics. | `false` |

## Sentry

| Variable | Description | Default |
| --- | --- | --- |
| `SENTRY_DSN` | [Sentry DSN](https://docs.sentry.io/platforms/ruby/configuration/options/#environment-variables). | — |
| `SETTINGS__SENTRY_TRACES_SAMPLE_RATE` | [Trace sample rate](https://docs.sentry.io/platforms/ruby/performance/#configure-the-sample-rate). | `0.0` |
| `SETTINGS__SENTRY_IGNORED_ERRORS` | Comma-separated exception names to exclude from Sentry reporting. | — |
| `SETTINGS__SENTRY_STRUCTURED_LOGGING_ENABLED` | Enable sending [Structured logs](https://docs.sentry.io/product/logs/) | `false` |
