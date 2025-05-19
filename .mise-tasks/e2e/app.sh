#!/usr/bin/env bash
#MISE description="Start application containers for local E2E test development"
#USAGE flag "--detached" help="Start services in detached mode" default="false"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
app_file="${MISE_PROJECT_ROOT}/.mise-tasks/e2e/support/docker-compose-app.yml"
compose_cmd="docker-compose -f ${app_file} -f ${services_file} --project-name e2e"
detached=$([ "${usage_detached}" == "true" ] && echo "-d --wait" || echo "")

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

if [ "$detached" == "" ]; then
  trap cleanup EXIT
fi

info "Building app image"
$compose_cmd build

echo ""
info "Starting service containers"
info "==> Pulling latest images"
$compose_cmd pull redis mongodb wiremock gogs
info "==> Starting containers"
$compose_cmd up -d --force-recreate --wait --scale web=0 --scale sidekiq=0 --scale setup=0

echo ""
info "Running migrations and dependency install"
$compose_cmd run --rm setup

echo ""
info "Starting rails service"
$compose_cmd up web sidekiq $detached
