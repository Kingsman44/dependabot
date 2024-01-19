#!/bin/bash

set -e

workspace=$1

source "${workspace}/.gitlab/script/utils.sh"

bash ${workspace}/.gitlab/script/build-core-helpers.sh bundler
echo ""

log_with_header "Install browsers"
npx playwright install
echo ""

log_with_header "Update npm packages"
npm ci --cache ${HOME}/.cache/npm

log_success "Setup completed! To start web server and sidekiq process, run 'start_app' command in the terminal."
