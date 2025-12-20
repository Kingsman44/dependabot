#!/bin/bash

if [ -z "$SSL_CERT_FILE" ] || [ ! -f "$SSL_CERT_FILE" ] || [ ! -s "$SSL_CERT_FILE" ]; then
  unset SSL_CERT_FILE
fi

if [ "$1" = "rails" ] && [ "$2" = "db:migrate" ]; then
  bundle exec rails db:prepare
fi

exec bundle exec "$@"
