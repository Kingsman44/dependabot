#!/bin/bash

set -e

if [[ "${SETTINGS__APP_COMPONENT}" == "web" ]]; then
  exec bundle exec rails server -b 0.0.0.0
else
  exec bundle exec sidekiq
fi
