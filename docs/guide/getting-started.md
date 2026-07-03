<script setup>
import { useData } from 'vitepress'

const { theme } = useData()
</script>

# Getting started

This section shows the simplest scenario to start using dependabot-gitlab

## Step 1: Add configuration file

Add configuration file `.gitlab/dependabot.yml` to the project. Minimal configuration requires following options to be present:

```yaml
version: 2
updates:
  - package-ecosystem: package-manager
    directory: /
    schedule:
      interval: daily
```

## Step 2: Set up access tokens

- Create Gitlab personal access token with `api` and `read_repository` access scopes and at least `Developer` role.
  - [GitLab Docs](https://docs.gitlab.com/ee/user/profile/personal_access_tokens.html)

- Create github personal access token with `public_repo` access scope if all your dependencies come from public repositories or `repo` scope if some dependencies might need to fetch changelog data from private repositories.
Setting up github access token is optional but due to very low rate limit for anonymous users, it is highly recommended for updates to work properly.
  - [GitHub Docs](https://docs.github.com/en/github/authenticating-to-github/creating-a-personal-access-token)

## Step 3: Run the app

### Stateless mode

Check out [standalone-mode](./standalone-mode.md) guide for details on how to add simple GitLab CI job to run dependency updates in GitLab CI or how to run it manually via `dbot-gitlab` cli tool.

### Service mode

Save gitlab url to environment variable `SETTINGS__GITLAB_URL`:

```sh
export SETTINGS__GITLAB_URL=https://gitlab.com
```

Save gitlab access token to environment variable `SETTINGS__GITLAB_ACCESS_TOKEN`:

```sh
export SETTINGS__GITLAB_ACCESS_TOKEN=gitlab_access_token
```

Save github access token to environment variable `SETTINGS__GITHUB_ACCESS_TOKEN`:

```sh
export SETTINGS__GITHUB_ACCESS_TOKEN=github_access_token
```

Start app using [docker compose](https://docs.docker.com/compose/):

```sh-vue
curl -s https://gitlab.com/dependabot-gitlab/dependabot/-/raw/{{ theme.appRef }}/docker-compose.yml | docker compose -f - up -d
```

#### Add project

Go to [http://localhost:3000](http://localhost:3000) and use `New project` button to add project to the list of projects that will be updated.
