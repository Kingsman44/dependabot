#!/usr/bin/env bash

#MISE description="Start services containers, like db and mock services"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"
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

trap cleanup EXIT

info "Starting services containers"
$compose_cmd up -d --force-recreate --wait

echo ""
info "Tailing wiremock logs"
$compose_cmd logs -f wiremock
