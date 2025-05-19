#!/usr/bin/env bash
#MISE description="Start interactive shell for backend test development"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
shell_file="${MISE_PROJECT_ROOT}/.mise-tasks/e2e/support/docker-compose-shell.yml"
compose_cmd="docker-compose -f ${shell_file} -f ${services_file} --project-name e2e"

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

trap cleanup EXIT

info "Building app image"
$compose_cmd build --pull

echo ""
info "Starting service containers"
info "==> Pulling latest images"
$compose_cmd pull redis mongodb wiremock gogs
info "==> Starting containers"
$compose_cmd up -d --force-recreate --wait --scale setup=0 --scale shell=0

echo ""
info "Running migrations and dependency install"
$compose_cmd run --rm setup

info "Starting interactive shell"
$compose_cmd run --rm --interactive shell bash
