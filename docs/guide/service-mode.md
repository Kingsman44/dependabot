# Service mode

Service mode runs persistent web and worker services, stores project and update data in PostgreSQL, and enables the UI,
webhooks, and scheduled updates. Deploy the application with the Helm chart or Docker Compose.

## Helm chart

The preferred production deployment uses the official [Helm chart](https://gitlab.com/dependabot-gitlab/chart) on a
Kubernetes cluster.

Install the application:

```sh
helm install dependabot-gitlab oci://registry.gitlab.com/dependabot-gitlab/chart/dependabot-gitlab
```

See the chart [values reference](https://gitlab.com/dependabot-gitlab/chart#values) for all configuration options.

### Terraform

The [`deploy` directory](https://gitlab.com/dependabot-gitlab/dependabot/-/blob/main/deploy) contains an example
[Terraform](https://www.terraform.io/) configuration for deploying the application to an existing Kubernetes cluster.

## Docker Compose

Use the provided [docker-compose.yml](https://gitlab.com/dependabot-gitlab/dependabot/-/blob/main/docker-compose.yml)
file to start the application with [Docker Compose](https://docs.docker.com/compose/):

```sh
docker compose up -d
```

::: info
The application uses a [Docker-in-Docker](https://www.howtogeek.com/devops/how-and-why-to-run-docker-inside-docker/)
setup to start updater containers. The worker container does not share images with the host Docker daemon, so it
downloads all updater images into its own Docker environment.
:::

### Custom `docker-compose.yml`

By default, the core image contains the `docker-compose.yml` template used to start updater containers dynamically.

When you use a custom template—for example, to pass additional environment variables—mount it inside the `worker`
container and set `SETTINGS__UPDATER_TEMPLATE_PATH` to its path. This allows the application to pass the custom settings
to updater containers.

Example:

```yaml
x-environment: &environment_variables
  SOME_ADDITIONAL_CUSTOM_ENV_VAR: foo

...

services:
  worker:
    image: *base_image
    depends_on:
      - postgres
      - migration
    volumes:
      - tmp:/home/dependabot/app/tmp
      - docker-certs-client:/certs/client:ro
      - $PWD/custom-docker-compose.yml:/home/dependabot/app/docker-compose.yml
    environment:
      <<: *environment_variables
      SETTINGS__UPDATER_TEMPLATE_PATH: /home/dependabot/app/docker-compose.yml
```
