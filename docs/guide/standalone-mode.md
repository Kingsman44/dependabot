# Standalone mode

Standalone mode runs stateless dependency updates without the persistent web and worker services. It is best suited to
scheduled [GitLab CI](https://docs.gitlab.com/ee/ci/) jobs.

The [dependabot-standalone CI/CD component](https://gitlab.com/dependabot-gitlab/dependabot-standalone) provides the
simplest GitLab CI setup.

Standalone mode does not support service-mode features such as:

- Merge request commands
- GitLab webhook integration
- Management through the UI

## Usage

### CLI

The [dbot-gitlab](https://gitlab.com/dependabot-gitlab/dbot-cli) CLI tool is default supported way of running dependency updates in standalone mode.
It requires local or remote access to a Docker daemon and runs dependency updates within Docker containers.

### Updater image

::: warning
This method is not recommended for production use! It operates dependency update tooling in direct way and might require inner workings understanding to adapt to specific cases.
:::

::: warning
Direct updater-image execution does not support the [credential proxy](../features/credential-proxy.md). The update
process can therefore access every supplied credential. Prefer the CI/CD component or `dbot-gitlab` when possible.

Due to lack of credentials proxy support, all credentials are stored in job json file in plain text and passed to underlying dependabot-core instrumentation. Because of this, credentials will be exposed in the job logs. Make sure to ensure the job logs are not exposed to unauthorized users or if executed in CI/CD environment, secret values are masked.

Passing credentials directly is not officially supported by `dependabot-core`, private registry authentication might not work as expected!
:::

It is possible to run updates directly from an ecosystem-specific Docker image. This can be useful if orchestration by `dbot-gitlab` using Docker is not available.
Dedicated `run.sh` script exists which is located in the `/home/dependabot/app/scripts` directory. This script must be executed from within particular ecosystem updater image.

Example:

```bash
./scripts/run.sh -h
Usage: ./scripts/run.sh --project-name PROJECT_NAME --package-ecosystem PACKAGE_ECOSYSTEM [options]

Options:
  --project-name PROJECT_NAME                 Project name to run updates for. Required.
  --package-ecosystem PACKAGE_ECOSYSTEM       Package ecosystem to update. Required.
  --directory DIRECTORY                       Directory containing dependency files.
  --config-name CONFIG_NAME                   Configuration entry name.
  --configuration-entry-name CONFIG_NAME      Alias for --config-name.
  --dependency-names DEPENDENCY_NAMES         Comma separated list of dependency names to update.
  --gitlab-token GITLAB_TOKEN                 GitLab access token.
  --merge-request-timeout SECONDS              Timeout for merge request creation or updates.
  --port PORT                                 Port to run the web server on.
  -h, --help                                  Show this help message.

Either --directory or --config-name must be present.
```

::: info
It is possible to pass the GitLab access token through `SETTINGS__GITLAB_ACCESS_TOKEN`. Other applicable
[environment variables](../config/environment.md) are also supported.
:::

#### CI/CD job

The following minimal CI/CD definition example would run dependency updater for bundler and npm ecosystems similar to how [Standalone CI/CD](https://gitlab.com/dependabot-gitlab/dependabot-standalone) component does. When using this mode, `dependabot-standalone` CI/CD component should NOT be included in the pipeline configuration.

```yaml
.dependency-update-job:
  image:
    name: andrcuns/dependabot-gitlab-${PACKAGE_MANAGER}:latest
    entrypoint: [""]
  variables:
    GIT_STRATEGY: none
    PACKAGE_MANAGER: $CI_JOB_NAME
    SETTINGS__GITLAB_URL: $CI_SERVER_URL
    SETTINGS__GITLAB_ACCESS_TOKEN: $GITLAB_ACCESS_TOKEN
    SETTINGS__GITHUB_ACCESS_TOKEN: $GITHUB_ACCESS_TOKEN
    SETTINGS__STANDALONE_CACHE_PATH: $CI_PROJECT_DIR/.dependabot/cache
  script:
    - cd /home/dependabot/app
    - ./scripts/run.sh --project-name "$CI_PROJECT_PATH" --package-ecosystem "$PACKAGE_MANAGER" --directory "${DIRECTORY:-/}"
  cache:
    - key: dependabot-${PACKAGE_MANAGER}
      policy: pull-push
      paths:
        - $CI_PROJECT_DIR/.dependabot/cache

bundler:
  extends: .dependency-update-job
  rules:
    - if: $DEPENDENCY_UPDATES_DISABLED
      when: never
    - if: '$CI_PIPELINE_SOURCE =~ /schedule|api|web/ && $PACKAGE_MANAGER_SET =~ /\bbundler\b/'

npm:
  extends: .dependency-update-job
  rules:
    - if: $DEPENDENCY_UPDATES_DISABLED
      when: never
    - if: '$CI_PIPELINE_SOURCE =~ /schedule|api|web/ && $PACKAGE_MANAGER_SET =~ /(\bnpm|yarn\b)/'
```
