# Contributing to dependabot-gitlab

We love your input! We want to make contributing to this project as easy and transparent as possible, whether it's:

- Reporting a bug
- Discussing the current state of the code
- Submitting a fix
- Proposing new features
- Becoming a maintainer

## We Develop with GitLab

We use GitLab to host code, to track issues and feature requests, as well as accept merge requests.

## All Code Changes Happen Through Merge Requests

Merge requests are the best way to propose changes to the codebase. We actively welcome your merge requests:

1. Fork the repo and create your branch from `main`.
2. If you've added code that should be tested, add tests.
3. Ensure pipeline passes.
4. Submit that merge request!

## Any contributions you make will be under the MIT Software License

In short, when you submit code changes, your submissions are understood to be under the same [MIT License](http://choosealicense.com/licenses/mit/) that covers the project. Feel free to contact the maintainers if that's a concern.

## Report bugs using GitLabs's [issues](https://docs.gitlab.com/ee/user/project/issues)

We use GitLab issues to track public bugs. Report a bug by [opening a new issue](https://gitlab.com/dependabot-gitlab/dependabot/-/issues/new); it's that easy!

## Use provided templates when submitting issues

Issues have predefined templates, please use those when submitting a new issues. The more information you provide, the more chance for a certain feature to be implemented or a certain bug to be fixed.

## Environment setup

Development setup relies on [mise](https://mise.jdx.dev/) and [docker](https://www.docker.com/) commands to be present.

### Local

To set up local environment, run the following commands:

```bash
mise install ruby node pnpm pre-commit
```

Then install all dependencies:

```bash
mise run pnpm ::: gem
```

### Frontend tooling

Vite+ is installed locally through pnpm. No global `vp` installation is required; mise manages Node.js and pnpm.
Build, lint, and formatter settings are consolidated in `vite.config.mts`.
The `bin/vite-plus` adapter preserves Vite Ruby's command-line interface for Rails.

```bash
pnpm run dev         # Vite+ frontend dev server
pnpm run server      # Rails and Vite+ together, via Vite Ruby
pnpm run build       # Production frontend assets
pnpm run check       # Formatting and syntax-only lint checks
pnpm run lint:fix    # Apply lint fixes
pnpm run fmt         # Format supported files
```

Playwright remains the E2E test runner, RSpec runs backend tests, and VitePress builds the documentation.
`vp test` runs Vitest, not these suites. Use `pnpm run e2e:test` and `bundle exec rspec` for existing tests.
To run a project script through Vite+ instead, use `pnpm exec vp run <task>`.

### Docker container

`mise` task exists to start development shell with all required dependencies for backend test execution. This task requires `docker compose`. To start development shell, run:

```bash
mise run e2e:shell
```

## Running tests

### Unit tests

Backend unit and integration tests can be executed with the following command:

```bash
bundle exec rspec
```

This command will automatically start database containers and run all tests.

### System tests

System tests require additional `mock` server setup. These tests should be executed in [development shell](#docker-container) environment. To run system tests, run following command:

```bash
bundle exec rspec --tag system
```

### E2E tests

To run E2E tests, run following command:

```bash
pnpm run e2e:test
```

For tests to run, instance of application and mock server needs to be running. There are several ways to set up environment for E2E tests

#### Local

Preferred way to run E2E tests is running tests locally with application running in docker containers. This allows to debug tests by viewing browser window. To set up environment, run following commands:

```bash
mise run e2e:app
```

##### Logs

To get logs for various components, run:

```bash
docker logs e2e-$(web|jobs|postgres|wiremock|gogs)
```

## References

This document was adapted from the basic open-source contribution [template](https://gist.github.com/briandk/3d2e8b3ec8daf5a27a62)
