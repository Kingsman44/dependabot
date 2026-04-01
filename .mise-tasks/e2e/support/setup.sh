#!/bin/bash

set -e

info() {
  echo -e "\033[1;34m$1\033[0m"
}

info "==> Installing Ruby dependencies..."
bundle check || bundle install

if [[ "${ENV_TYPE}" != "ecosystem-shell" ]]; then
  echo ""
  info "==> Installing JavaScript dependencies..."
  npm install
fi

echo ""
info "==> Running db setup..."
bundle exec rails db:prepare
