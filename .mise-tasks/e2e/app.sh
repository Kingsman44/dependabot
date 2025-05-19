#!/usr/bin/env bash

#MISE description="Start development environment for local e2e test development and execution"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"
export ROOT_DIR="${MISE_PROJECT_ROOT}"
export COMPOSE_BAKE="true"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
app_file="${MISE_PROJECT_ROOT}/.mise-tasks/e2e/support/docker-compose.yml"
compose_cmd="docker-compose -f ${services_file} -f ${app_file} --project-name e2e"

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

trap cleanup EXIT

info "Starting db containers"
$compose_cmd up -d --force-recreate --scale web=0 --scale sidekiq=0 --scale setup=0

echo ""
info "Running migrations and dependency install"
$compose_cmd up --build setup

echo ""
info "Starting rails service"
$compose_cmd up --build web sidekiq
