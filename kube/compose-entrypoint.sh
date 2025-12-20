#!/bin/bash

set -e

if [ -z "$SSL_CERT_FILE" ] || [ ! -f "$SSL_CERT_FILE" ] || [ ! -s "$SSL_CERT_FILE" ]; then
  unset SSL_CERT_FILE
fi

wait_for_db() {
  local max_attempts=10
  local attempt=1

  echo "Waiting for database to be ready..."

  while [ $attempt -le $max_attempts ]; do
    if bundle exec rails background_tasks:check_db > /dev/null 2>&1; then
      echo "Database is ready!"
      return 0
    fi

    echo "Database not ready yet (attempt $attempt/$max_attempts), waiting..."
    sleep 2
    attempt=$((attempt + 1))
  done

  echo "Database failed to become ready after $max_attempts attempts"
  return 1
}

# Docker level postgres container healthcheck returns ready too early as it has a restart procedure in it's initial startup
# Secondary check ensures that the DB is fully ready before proceeding
wait_for_db

if [ "$1" = "rails" ] && [ "$2" = "db:migrate" ]; then
  bundle exec rails db:prepare
fi

exec bundle exec "$@"
