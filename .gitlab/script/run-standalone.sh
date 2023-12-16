#!/bin/bash

set -euo pipefail

source "$(dirname "$0")/utils.sh"

network="dependabot"

log_with_header "Setup gitlab mock"
log "** Creating '${network}' network **"
docker network create $network

log "** Pulling image '${MOCK_IMAGE}' **"
docker pull --quiet $MOCK_IMAGE

log "** Starting gitlab mock service **"
docker run -d \
  --network $network \
  --name gitlab \
  -p 8080:8080 \
  -p 8081:8081 \
  ${MOCK_IMAGE}

log "** Setting mock expectations **"
script/set-mock.sh standalone docker

log_with_header "Running standalone gem dependency updates"
log "** Pulling image '${BUNDLER_IMAGE}' **"
docker pull --quiet $BUNDLER_IMAGE

log "** Running rake task 'dependabot:update[dependabot-gitlab/testing,bundler,/]' **"
command time -o time.txt -f "%e" docker run --rm -i \
  -e SETTINGS__GITLAB_URL=http://gitlab:8080 \
  -e SETTINGS__GITLAB_ACCESS_TOKEN=e2e-test \
  -e SETTINGS__GITHUB_ACCESS_TOKEN="${GITHUB_ACCESS_TOKEN_TEST:-}" \
  -e SETTINGS__STANDALONE=true \
  -e SETTINGS__LOG_LEVEL=debug \
  -e SETTINGS__LOG_COLOR=true \
  -e SECRET_KEY_BASE=secret \
  --network $network \
  $BUNDLER_IMAGE \
  rake 'dependabot:update[dependabot-gitlab/testing,bundler,/]'
