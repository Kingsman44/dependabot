# dependabot-gitlab

[![Codacy Badge](https://app.codacy.com/project/badge/Coverage/8d62ce5bf40c46bea3981e821c91178e)](https://app.codacy.com/gl/dependabot-gitlab/dependabot/dashboard?utm_source=gl&utm_medium=referral&utm_content=&utm_campaign=Badge_coverage)
[![Codacy Badge](https://app.codacy.com/project/badge/Grade/8d62ce5bf40c46bea3981e821c91178e)](https://app.codacy.com/gl/dependabot-gitlab/dependabot/dashboard?utm_source=gl&utm_medium=referral&utm_content=&utm_campaign=Badge_grade)
[![Pipeline](https://gitlab.com/dependabot-gitlab/dependabot/badges/main/pipeline.svg)](https://gitlab.com/dependabot-gitlab/dependabot/-/commits/main)
[![Gitlab Docs](https://img.shields.io/badge/documentation-dependabot--gitlab-blue)](https://dependabot-gitlab.gitlab.io/dependabot)
[![Github Docs](https://img.shields.io/badge/documentation-github-blue)](https://docs.github.com/en/code-security/dependabot/dependabot-version-updates/configuration-options-for-the-dependabot.yml-file)
[![Support](https://img.shields.io/badge/support-Buy%20me%20a%20coffee-orange)](https://ko-fi.com/B0B1CI3AV)

**This project is not affiliated with, funded by, or developed by the Dependabot team, GitHub or GitLab**

**This software is Work in Progress: features will appear and disappear, API will be changed, bugs will be introduced, your feedback is always welcome!**

`dependabot-gitlab` is an application that orchestrates [dependabot-core](https://github.com/dependabot/dependabot-core) library to create dependency update merge requests for GitLab projects. This repository does not contain any code related to dependency update logic, it only provides a way to run dependabot-core in a GitLab environment.

## Documentation

Application documentation can be found at <https://dependabot-gitlab.gitlab.io/dependabot>

## Release versioning

Application versioning follows [Semantic Versioning](https://semver.org/) specification but with `alpha` suffix to indicate that application as whole is not considered stable yet.

- `MAJOR` version is bumped when breaking changes are introduced.
- `MINOR` version is bumped when new features are added or version of `dependabot-core` component has been updated.
- `PATCH` version is bumped when bugs are fixed.

## Docker images

### Core application image

- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab)](https://hub.docker.com/r/andrcuns/dependabot-gitlab) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab?label=dependabot-gitlab)](https://hub.docker.com/r/andrcuns/dependabot-gitlab)

### Ecosystem updater images

- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-npm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-npm) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-npm?label=dependabot-gitlab-npm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-npm)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-pip)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pip) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-pip?label=dependabot-gitlab-pip)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pip)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-conda)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-conda) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-conda?label=dependabot-gitlab-conda)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-conda)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-maven)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-maven) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-maven?label=dependabot-gitlab-maven)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-maven)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-gradle)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gradle) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-gradle?label=dependabot-gitlab-gradle)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gradle)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-nuget)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-nuget) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-nuget?label=dependabot-gitlab-nuget)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-nuget)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-cargo)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-cargo) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-cargo?label=dependabot-gitlab-cargo)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-cargo)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-composer)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-composer) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-composer?label=dependabot-gitlab-composer)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-composer)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-mix)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-mix) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-mix?label=dependabot-gitlab-mix)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-mix)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-bundler)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bundler) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bundler?label=dependabot-gitlab-bundler)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bundler)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-gitsubmodule)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gitsubmodule) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-gitsubmodule?label=dependabot-gitlab-gitsubmodule)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gitsubmodule)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-elm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-elm) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-elm?label=dependabot-gitlab-elm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-elm)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-docker)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-docker) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-docker?label=dependabot-gitlab-docker)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-docker)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-terraform)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-terraform) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-terraform?label=dependabot-gitlab-terraform)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-terraform)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-pub)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pub) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-pub?label=dependabot-gitlab-pub)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pub)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-gomod)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gomod) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-gomod?label=dependabot-gitlab-gomod)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-gomod)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-swift)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-swift) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-swift?label=dependabot-gitlab-swift)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-swift)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-devcontainers)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-devcontainers) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-devcontainers?label=dependabot-gitlab-devcontainers)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-devcontainers)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-bun)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bun) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bun?label=dependabot-gitlab-bun)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bun)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-docker-compose)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-docker-compose) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-docker-compose?label=dependabot-gitlab-docker-compose)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-docker-compose)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-dotnet-sdk)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-dotnet-sdk) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bun?label=dependabot-gitlab-dotnet-sdk)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-dotnet-sdk)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-uv)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-uv) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bun?label=dependabot-gitlab-uv)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-uv)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-helm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-helm) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bun?label=dependabot-gitlab-helm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-helm)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-bazel)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bazel) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-bazel?label=dependabot-gitlab-bazel)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-bazel)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-julia)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-julia) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-julia?label=dependabot-gitlab-julia)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-julia)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-nix)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-nix) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-nix?label=dependabot-gitlab-nix)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-nix)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-opentofu)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-opentofu) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-opentofu?label=dependabot-gitlab-opentofu)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-opentofu)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-pre-commit)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pre-commit) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-pre-commit?label=dependabot-gitlab-pre-commit)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-pre-commit)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-rust-toolchain)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-rust-toolchain) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-rust-toolchain?label=dependabot-gitlab-rust-toolchain)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-rust-toolchain)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-vcpkg)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-vcpkg) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-vcpkg?label=dependabot-gitlab-vcpkg)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-vcpkg)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-apm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-apm) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-apm?label=dependabot-gitlab-apm)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-apm)
- [![pulls](https://img.shields.io/docker/pulls/andrcuns/dependabot-gitlab-sbt)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-sbt) [![size](https://img.shields.io/docker/image-size/andrcuns/dependabot-gitlab-sbt?label=dependabot-gitlab-sbt)](https://hub.docker.com/r/andrcuns/dependabot-gitlab-sbt)

## Changelog

Detailed changes for releases can be found in [CHANGELOG](./CHANGELOG.md) file or on [Releases](https://gitlab.com/dependabot-gitlab/dependabot/-/releases) page

## Contribution

- Take a look at [contribution](./CONTRIBUTING.md) guidelines

## Support

If you find this project useful, you can help me cover hosting costs of my `dependabot-gitlab` test instance:

[![ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/B0B1CI3AV)

## Attributions

UI of this project is built with the help of following icons:

- <a href="https://www.flaticon.com/free-icons/empty" title="empty icons">Empty icons created by smashingstocks - Flaticon</a>
