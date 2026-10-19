#!/bin/bash

set -e

if [[ "${SETTINGS__APP_COMPONENT}" == "web" ]]; then
  # in case bundler version in lockfile differs from the one in the image
  # it needs to be installed manually as `pnpm run server` does not perform that step
  gem install bundler -v $(cat ./Gemfile.lock | grep "BUNDLED WITH" -A 1 | tail -n 1 | tr -d ' ')
  exec pnpm run server
else
  exec bundle exec good_job start --probe-port=7001
fi
