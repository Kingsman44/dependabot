#!/bin/bash

set -e

usage() {
  cat <<USAGE
Usage: $0 --project-name PROJECT_NAME --package-ecosystem PACKAGE_ECOSYSTEM [options]

Options:
  --project-name PROJECT_NAME                 Project name to run updates for. Required.
  --package-ecosystem PACKAGE_ECOSYSTEM       Package ecosystem to update. Required.
  --directory DIRECTORY                       Directory containing dependency files.
  --config-name CONFIG_NAME                   Configuration entry name.
  --configuration-entry-name CONFIG_NAME      Alias for --config-name.
  --dependency-names DEPENDENCY_NAMES         Comma separated list of dependency names to update.
  --gitlab-token GITLAB_TOKEN                 GitLab access token.
  --merge-request-timeout SECONDS              Timeout for merge request creation or updates.
  --port PORT                                 Port to run the web server on.
  -h, --help                                  Show this help message.

Either --directory or --config-name must be present.
USAGE
}

require_value() {
  local flag="$1"
  local value="${2:-}"

  if [[ -z "$value" || "$value" == --* ]]; then
    echo "Missing value for ${flag}" >&2
    usage >&2
    exit 1
  fi
}

while [[ $# -gt 0 ]]; do
  case "$1" in
  --project-name)
    require_value "$1" "$2"
    export STANDALONE__PROJECT_NAME="$2"
    shift 2
    ;;
  --package-ecosystem)
    require_value "$1" "$2"
    export STANDALONE__PACKAGE_ECOSYSTEM="$2"
    shift 2
    ;;
  --directory)
    require_value "$1" "$2"
    export STANDALONE__DIRECTORY="$2"
    shift 2
    ;;
  --config-name | --configuration-entry-name)
    require_value "$1" "$2"
    export STANDALONE__CONFIGURATION_ENTRY_NAME="$2"
    shift 2
    ;;
  --dependency-names)
    require_value "$1" "$2"
    export STANDALONE__DEPENDENCY_NAMES="$2"
    shift 2
    ;;
  --merge-request-timeout)
    require_value "$1" "$2"
    export DEPENDABOT_PULL_REQUEST_TIMEOUT="$2"
    shift 2
    ;;
  --port)
    require_value "$1" "$2"
    export PORT="$2"
    shift 2
    ;;
  --gitlab-token)
    require_value "$1" "$2"
    export SETTINGS__GITLAB_ACCESS_TOKEN="$2"
    shift 2
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    echo "Unknown argument: $1" >&2
    usage >&2
    exit 1
    ;;
  esac
done

if [[ -z "$STANDALONE__PROJECT_NAME" ]]; then
  echo "Missing required argument: --project-name" >&2
  usage >&2
  exit 1
fi

if [[ -z "$STANDALONE__PACKAGE_ECOSYSTEM" ]]; then
  echo "Missing required argument: --package-ecosystem" >&2
  usage >&2
  exit 1
fi

if [[ -z "$STANDALONE__DIRECTORY" && -z "$STANDALONE__CONFIGURATION_ENTRY_NAME" ]]; then
  echo "Missing required argument: either --directory or --config-name" >&2
  usage >&2
  exit 1
fi

export DEPENDABOT_JOB_ID=$(((RANDOM << 1) | 1))
export DEPENDABOT_JOB_TOKEN="local-run"
export DEPENDABOT_API_URL="http://localhost:${PORT:=3000}/api/internal"
export DEPENDABOT_REPO_CONTENTS_PATH="/home/dependabot/app/tmp/dependabot/${DEPENDABOT_JOB_ID}/repo-contents"
export DEPENDABOT_JOB_PATH="/home/dependabot/app/tmp/dependabot/${DEPENDABOT_JOB_ID}/job.json"
export SETTINGS__CREDENTIAL_PROXY_ENABLED="false"
export RAILS_ENV="standalone"
export SECRET_KEY_BASE="local-run"

bundle exec rails standalone:prepare
bundle exec rails standalone:create_run

cleanup_server() {
  if [[ -n "${server_pid:-}" ]] && kill -0 "$server_pid" 2>/dev/null; then
    kill "$server_pid"
    wait "$server_pid" 2>/dev/null || true
  fi
}

terminate() {
  cleanup_server
  exit 0
}

trap cleanup_server EXIT
trap terminate INT TERM

export SETTINGS__APP_COMPONENT="web"
bundle exec rails server -p "$PORT" >log/web.log 2>&1 &
server_pid=$!

export SETTINGS__APP_COMPONENT="updater"
bundle exec rake dependabot:build_job_json
cd "$DEPENDABOT_HOME/dependabot-updater"

# java ecosystems have custom entry point that handles proxy certs
if [ -f /usr/local/bin/java-truststore-entrypoint.sh ]; then
  exec /usr/local/bin/java-truststore-entrypoint.sh bin/run update_files
else
  exec bin/run update_files
fi
