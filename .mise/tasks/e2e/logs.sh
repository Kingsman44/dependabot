#!/usr/bin/env bash
#MISE description="Print logs for E2E environment"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"

services_file="${MISE_PROJECT_ROOT}/.mise/compose/docker-compose.yml"
app_file="${MISE_PROJECT_ROOT}/.mise/tasks/e2e/support/docker-compose-app.yml"
compose_cmd="docker-compose -f ${app_file} -f ${services_file} --project-name e2e"

eval "$compose_cmd logs"
