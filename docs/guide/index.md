# What is dependabot-gitlab?

`dependabot-gitlab` automates dependency update merge requests for GitLab projects. It uses
[dependabot-core](https://github.com/dependabot/dependabot-core) for dependency update logic and adds GitLab-specific
orchestration, merge request management, and security update features.

## Choose an operating mode

- **Service mode** runs persistent web and worker services. Deploy it with the
  [Helm chart](./service-mode.md#helm-chart) or [Docker Compose](./service-mode.md#docker-compose) to manage multiple
  projects from one application.
- **Standalone mode** runs stateless dependency updates from GitLab CI or the `dbot-gitlab` CLI. It is the simplest
  option when you do not need the UI, webhooks, or other service-mode features.

See [Getting started](./getting-started.md) to configure your first project.

::: warning
The `dependabot-gitlab` project is not affiliated with, funded by, or developed by the Dependabot team, GitHub, or
GitLab.
:::

::: warning
`dependabot-gitlab` is still considered to be in alpha. It supports standard dependency update workflows, but releases
may contain bugs or breaking changes.
:::

## Container images

::: info
In service mode, the application starts updater containers dynamically and caches their images. Avoid rolling `latest`
or `nightly` tags because the application and updater images can become out of sync. Use the same version-specific tag
for every image.
:::

The application is distributed as Docker images with immutable tags that follow
[semantic versioning](https://semver.org/). The `latest` tag identifies the latest stable release, while `nightly`
identifies the latest development build.

Two image types are available:

- Core images
- Updater images

### Core image

The core image runs the `web` and `worker` containers. It does not contain package managers or language runtimes.

The image is available from these registries:

<!--@include: ../guide/core-images.md-->

### Updater images

Each updater image contains the package managers and language runtimes required by a supported dependabot-core
ecosystem. Service-mode orchestration and the standalone `dbot-gitlab` CLI start these images automatically; most users
should not run them directly.

For advanced use cases, run a dependency update from an updater image with the `scripts/run.sh` script. See
[Advanced usage](./standalone-mode.md#advanced-usage).

Updater images are available from these registries:

<!--@include: ../guide/updater-images.md-->
