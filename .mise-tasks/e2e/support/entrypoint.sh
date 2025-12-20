#!/bin/bash

set -e

if [[ "${SETTINGS__APP_COMPONENT}" == "web" ]]; then
  exec bun run server
else
  exec bundle exec good_job start
fi
