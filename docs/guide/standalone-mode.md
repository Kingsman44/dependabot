# Standalone mode

Application can be used in a stateless cli like mode. This mode is most useful to run dependency updates from [Gitlab CI](https://docs.gitlab.com/ee/ci/).

[dependabot-gitlab/dependabot-standalone](https://gitlab.com/dependabot-gitlab/dependabot-standalone) describes the best way to run dependency updates from gitlab ci as simple stateless jobs.

Simple stateless setup does not support many of the more advanced features like:

- merge request commands
- webhook integration with GitLab instance
- management via UI

## Prerequisites (v6+)

Starting with major release **v6**, standalone mode no longer runs dependency updates in-process. Instead, the standalone container acts as an orchestrator and starts the ecosystem-specific **updater** container (and optionally a **credentials proxy** sidecar) via `docker compose run` for every job.

This means the host running the standalone process must provide a working Docker environment:

- **Docker Engine** installed and running on the host.
- **Docker Compose v2 plugin** available as `docker compose` (the legacy `docker-compose` binary is not supported).
- **Access to the Docker daemon socket** for the user/process running standalone. When running standalone itself inside a container (e.g. as a GitLab CI job), mount `/var/run/docker.sock` into the container or point `DOCKER_HOST` at a reachable daemon. Docker-in-Docker (`dind`) is also supported.
- **Ability to pull images** from the configured registry. By default the orchestrator pulls:
  - `andrcuns/dependabot-gitlab-<ecosystem>:<version>` — one image per ecosystem (override via `SETTINGS__UPDATER_IMAGE_PATTERN`).
  - The credentials proxy image when `SETTINGS__CREDENTIAL_PROXY_ENABLED=true` (override via `SETTINGS__PROXY_IMAGE`).
- **Compose template file** present at `SETTINGS__UPDATER_TEMPLATE_PATH` (defaults to `docker-compose.yml`) defining the `x-updater` anchor. The image distributed by the project already ships with a working default.
- **Writable host cache directory** at `SETTINGS__STANDALONE_CACHE_PATH` (default `<repo>/tmp/cache`). It is bind-mounted into the updater container, so it must exist on the host filesystem and be readable/writable by the daemon.

### Required environment

- `RAILS_ENV=standalone` — enables standalone mode.
- `SETTINGS__GITLAB_ACCESS_TOKEN` — mandatory in standalone mode; boot fails without it.
- `SECRET_KEY_BASE` — required by Rails and for proxy config encryption.

### Recommended environment

- `SETTINGS__CREDENTIAL_PROXY_ENABLED=true` — keeps the default credentials proxy sidecar enabled.
- `SETTINGS__GITHUB_ACCESS_TOKEN` — avoids GitHub API rate limits when resolving release notes and vulnerability data.
- `SETTINGS__COMPOSE_UPDATER_ALWAYS_PULL=true` — forces `--pull always` to keep updater images up to date between runs (ignored when the proxy is enabled).

For the full list of supported options see [environment variables](../config/environment.md).

## SQLite scratch state

Standalone mode uses `/tmp/sqlite/dependabot-standalone.sqlite3` as run-duration scratch state. The file is deleted and recreated for each run. It is not a cache and must not be persisted between runs.

## CLI orchestration contract

Standalone CLI orchestration uses separate trust boundaries: web is trusted and performs full boot-time setup before serving callbacks; updater is untrusted and receives only DB/job input artifacts plus proxy/API environment; proxy receives generated credential config and mediates updater outbound network access.

The expected phase order is: CLI generates one callback token and passes it as `ENCRYPTED_DEPENDABOT_JOB_TOKEN` to web and updater containers, CLI starts web container, web boot prepares SQLite and proxy config then starts Rails, CLI waits for web healthcheck, CLI starts proxy, CLI starts updater, updater decrypts the token while building `job.json` and runs `update_files`, then CLI removes all containers and temporary state.
