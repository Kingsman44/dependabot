#!/bin/bash

set -e

info() {
  echo -e "\033[1;34m$1\033[0m"
}

if [ "${BUILD_UPDATER_IMAGE}" == "true" ]; then
  info "==> Building updater image..."
  mise run build-image --image-type bundler
fi

if [ "${SKIP_ENV_SETUP}" == "true" ]; then
  info "==> Skipping environment setup..."
  exit 0
fi

info "==> Installing Ruby dependencies..."
bundle check || bundle install

info "==> Installing JavaScript dependencies..."
pnpm install --frozen-lockfile

echo ""
info "==> Running db setup..."
bundle exec rails db:prepare
