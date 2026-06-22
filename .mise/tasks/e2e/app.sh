#!/usr/bin/env bash
#MISE description="Start application containers for local E2E test development"
#USAGE flag "--detached" help="Start services in detached mode" default="false"
#USAGE flag "--no-auth" help="Start services without authentication" default="false"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
app_file="${MISE_PROJECT_ROOT}/.mise/tasks/e2e/support/docker-compose-app.yml"
compose_cmd="SETTINGS__ANONYMOUS_ACCESS="$usage_no_auth" docker-compose -f ${app_file} -f ${services_file} --project-name e2e"
detached=$([ "${usage_detached}" == "true" ] && echo "-d --wait" || echo "")

cleanup() {
  echo ""
  info "Cleaning up containers"
  eval $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

if [ "$detached" == "" ]; then
  trap cleanup EXIT
fi

info "Building app image"
eval $compose_cmd build

echo ""
info "Starting service containers"
info "==> Pulling latest images"
eval $compose_cmd pull postgres wiremock gogs
info "==> Starting containers"
eval $compose_cmd up -d --force-recreate --wait --scale web=0 --scale jobs=0 --scale setup=0

echo ""
info "Running migrations and dependency install"
eval $compose_cmd run --rm setup

echo ""
info "Starting rails service"
eval $compose_cmd up web jobs $detached
