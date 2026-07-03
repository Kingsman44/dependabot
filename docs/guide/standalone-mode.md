# Standalone mode

Application can be used in a stateless cli like mode. This mode is most useful to run dependency updates from [Gitlab CI](https://docs.gitlab.com/ee/ci/).

[dependabot-gitlab/dependabot-standalone](https://gitlab.com/dependabot-gitlab/dependabot-standalone) defines CI/CD component for running dependency updates in Gitlab CI.

Simple stateless setup does not support many of the more advanced features like:

- merge request commands
- webhook integration with GitLab instance
- management via UI

## dbot-gitlab

Manual execution in `standalone` stateless mode is supported via [dbot-gitlab](https://gitlab.com/dependabot-gitlab/dbot-cli) cli tool. `dbot-gitlab` requires either local or remote access to the Docker daemon to run dependency updates.

`dbot-gitlab` uses [credentials-proxy](../features/credentials-proxy.md) by default without an option to disable it.

## Advanced usage

::: warning
This mode is not recommended because it does not support [credentials-proxy](../features/credentials-proxy.md), so all credentials are exposed to update process.
:::

It is possible to trigger dependency update run manually from within a particular ecosystem docker image. This can be useful for CI/CD setups that are not allowed to run Docker commands directly.

Dependency updates can be triggered via `scripts/run.sh` script:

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
  --port PORT                                 Port to run the web server on.
  -h, --help                                  Show this help message.

Either --directory or --config-name must be present.
```

::: info
GitLab access token can be passed via `SETTINGS__GITLAB_ACCESS_TOKEN` environment variable.
Other applicable [environment variables](../config/environment.md) are also supported.
:::

### CI/CD job

Minimal example of CI/CD job that triggers dependency update directly from within a particular ecosystem docker image:

```yaml
.dependabot-gitlab:
  image:
    name: andrcuns/dependabot-gitlab:latest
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
    - ./scripts/run.sh --project-name "$CI_PROJECT_PATH" --package-ecosystem "$PACKAGE_MANAGER" --directory "${DIRECTORY:-/}" --dependency-names "rails"
  cache:
    - key: dependabot
      policy: pull-push
      paths:
        - $CI_PROJECT_DIR/.dependabot/cache

bundler:
  extends: .dependabot-gitlab
  rules:
    - if: $DEPENDENCY_UPDATES_DISABLED
      when: never
    - if: '$CI_PIPELINE_SOURCE =~ /schedule|api|web/ && $PACKAGE_MANAGER_SET =~ /\bbundler\b/'
```
