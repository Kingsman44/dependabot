#!/usr/bin/env bash
#MISE description="Start application containers for local E2E test development"
#USAGE arg "<action>" help="Action to perform (start|down|rebuild)" default="start" {
#USAGE choices "start" "down" "rebuild"
#USAGE }
#USAGE flag "--detached" help="Start services in detached mode" default="false"
#USAGE flag "--no-auth" help="Start services without authentication" default="false"
#USAGE flag "--down" help="Stop services" default="false"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"

services_file="${MISE_PROJECT_ROOT}/.mise/compose/docker-compose.yml"
app_file="${MISE_PROJECT_ROOT}/.mise/tasks/e2e/support/docker-compose-app.yml"
compose_cmd="SETTINGS__ANONYMOUS_ACCESS="$usage_no_auth" docker-compose -f ${app_file} -f ${services_file} --project-name e2e"
detached=$([ "${usage_detached}" == "true" ] && echo "-d --wait" || echo "")

tear_down() {
  echo ""
  info "Tearing down services"
  eval "$compose_cmd down --remove-orphans"
  echo ""
  success "Environment shut down successfully"
}

cleanup() {
  tear_down
  exit 0
}

if [ "${usage_action}" == "down" ]; then
  tear_down
  exit 0
fi

if [ "${usage_action}" == "rebuild" ]; then
  info "Rebuilding updater image"
  eval "SKIP_ENV_SETUP=true $compose_cmd run --rm setup"
  exit 0
fi

if [ "$detached" == "" ]; then
  trap cleanup EXIT
fi

info "Building app image"
eval "$compose_cmd build"

echo ""
info "Starting service containers"
info "==> Pulling latest images"
eval "$compose_cmd pull postgres wiremock gogs docker"
info "==> Starting containers"
eval "$compose_cmd up -d --force-recreate --wait postgres wiremock gogs docker"

echo ""
info "Running setup"
eval "$compose_cmd run --rm setup"

echo ""
info "Starting rails service"
eval "$compose_cmd up web jobs $detached"
