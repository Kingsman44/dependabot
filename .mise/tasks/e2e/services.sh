#!/usr/bin/env bash
#MISE description="Start services containers, like db and mock services"
#USAGE flag "--detached" help="Start services in detached mode" default="false"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"
export ROOT_DIR="${MISE_PROJECT_ROOT}"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
compose_cmd="docker-compose -f ${services_file} --project-name e2e"

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Services shut down successfully"
  exit 0
}

if [[ "${usage_detached}" != "true" ]]; then
  trap cleanup EXIT
fi

info "Starting services containers"
$compose_cmd up -d --force-recreate --wait

if [[ "${usage_detached}" != "true" ]]; then
  echo ""
  info "Tailing wiremock logs"
  $compose_cmd logs -f wiremock
fi
