#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/utils.sh"

export BASE_IMAGE=$APP_IMAGE

log_with_header "Setting up dependabot app"
log "** Pulling docker images **"
docker compose pull --quiet --include-deps 2>/dev/null
log_success "done!"

log "** Running migrations **"
docker compose run --rm migration 2>&1
log_success "done!"

log "** Starting app **"
docker compose up --wait
log_success "done!"

log_with_header "Setting up gitlab mock"
log "** Pulling image '${MOCK_IMAGE}' **"
docker pull --quiet $MOCK_IMAGE

log "** Starting gitlab mock service **"
docker run -d \
  --network "${COMPOSE_PROJECT_NAME}_default" \
  --name gitlab \
  -p 8080:8080 \
  -p 8081:8081 \
  ${MOCK_IMAGE}

log "** Setting mock expectations **"
script/set-mock.sh deploy docker
