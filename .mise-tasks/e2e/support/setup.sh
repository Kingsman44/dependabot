#!/bin/bash

set -e

info() {
  echo -e "\033[1;34m$1\033[0m"
}

info "==> Installing Ruby dependencies..."
bundle check || bundle install

echo ""
info "==> Installing JavaScript dependencies..."
bun install

echo ""
info "==> Running db migrations..."
bundle exec rails db:create
bundle exec rails db:migrate
