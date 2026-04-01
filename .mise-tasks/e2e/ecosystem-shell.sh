#!/usr/bin/env bash
#MISE description="Start interactive shell in ecosystem specific environment for real update issue debugging"
#USAGE flag "--gitlab-token <token>" help="GitLab access token"
#USAGE flag "--github-token <token>" help="GitHub access token" default=""
#USAGE flag "--ecosystem <ecosystem>" help="Ecosystem to use for the interactive shell" default="bundler"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"
export SETTINGS__GITLAB_ACCESS_TOKEN="${usage_gitlab_token}"
export SETTINGS__GITHUB_ACCESS_TOKEN="${usage_github_token}"
export ECOSYSTEM="${usage_ecosystem}"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
shell_file="${MISE_PROJECT_ROOT}/.mise-tasks/e2e/support/docker-compose-ecosystem-shell.yml"
compose_cmd="docker-compose -f ${shell_file} -f ${services_file} --project-name standalone-shell"

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

trap cleanup EXIT

info "Building ecosystem $ECOSYSTEM image"
$compose_cmd build --pull

echo ""
info "Starting service containers"
info "==> Pulling latest images"
$compose_cmd pull postgres
info "==> Starting postgres"
$compose_cmd up -d --force-recreate --wait \
  --scale setup=0 \
  --scale ecosystem-shell=0 \
  --scale gogs=0 \
  --scale wiremock=0

echo ""
info "Running migrations and dependency install"
$compose_cmd run --rm setup

info "Starting interactive shell"
$compose_cmd run --rm --interactive ecosystem-shell bash
