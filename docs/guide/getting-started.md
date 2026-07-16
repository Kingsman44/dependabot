<script setup>
import { useData } from "vitepress";

const { theme } = useData();
</script>

# Getting started

This guide covers the minimum configuration required to run dependency updates with `dependabot-gitlab`.

## Step 1: Add a configuration file

Add `.gitlab/dependabot.yml` to the project repository. A minimal configuration contains the following options:

```yaml
version: 2
updates:
  - package-ecosystem: package-manager
    directory: /
    schedule:
      interval: daily
```

Replace `package-manager` with a [supported package ecosystem](../config/configuration.md#update-options).

## Step 2: Set up access tokens

- Create a GitLab personal access token with the `api` and `read_repository` scopes. The token owner must have at least
  the Developer role in each project that `dependabot-gitlab` will update.
  - See the [GitLab personal access token documentation](https://docs.gitlab.com/ee/user/profile/personal_access_tokens.html).
- Optionally, create a GitHub personal access token. Use the `public_repo` scope when every dependency comes from a
  public repository, or the `repo` scope when release notes or changelogs may come from private repositories. Without a
  token, GitHub's anonymous API rate limit can prevent updates from completing reliably.
  - See the [GitHub personal access token documentation](https://docs.github.com/en/github/authenticating-to-github/creating-a-personal-access-token).

## Step 3: Choose how to run the application

### Standalone mode

Use [standalone mode](./standalone-mode.md) to run stateless dependency updates from a GitLab CI job or with the
`dbot-gitlab` CLI.

```sh
npx dbot-gitlab update --project-name group/project --package-ecosystem npm --directory "/" --gitlab-token "$DEPENDABOT_GITLAB_TOKEN"
```

### Service mode

Set the GitLab URL:

```sh
export SETTINGS__GITLAB_URL=https://gitlab.com
```

Set the GitLab access token:

```sh
export SETTINGS__GITLAB_ACCESS_TOKEN=gitlab_access_token
```

If you created a GitHub access token, set it as well:

```sh
export SETTINGS__GITHUB_ACCESS_TOKEN=github_access_token
```

Start the application with [Docker Compose](https://docs.docker.com/compose/):

```sh-vue
curl -s https://gitlab.com/dependabot-gitlab/dependabot/-/raw/{{ theme.appRef }}/docker-compose.yml | docker compose -f - up -d
```

For production deployment options, see [Service mode](./service-mode.md).

#### Add a project

Open [http://localhost:3000](http://localhost:3000), select **New project**, and add the project that you want to update.
