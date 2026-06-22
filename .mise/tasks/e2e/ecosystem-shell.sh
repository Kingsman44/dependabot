#!/usr/bin/env bash
#MISE description="Start interactive shell in ecosystem specific environment for real update issue debugging"
#USAGE flag "--gitlab-token <token>" help="GitLab access token"
#USAGE flag "--github-token <token>" help="GitHub access token" default=""
#USAGE flag "--ecosystem <ecosystem>" help="Ecosystem to use for the interactive shell" default="bundler"
#USAGE flag "--proxy" help="Enable credential proxy sidecar to simulate production proxy setup" default="false"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"

export ROOT_DIR="${MISE_PROJECT_ROOT}"
export DEPENDABOT_VERSION="$(dependabot_version)"
export COMPOSE_BAKE="true"
export SETTINGS__GITLAB_ACCESS_TOKEN="${usage_gitlab_token}"
export SETTINGS__GITHUB_ACCESS_TOKEN="${usage_github_token}"
export ECOSYSTEM="${usage_ecosystem}"
export PROXY_ENABLED="${usage_proxy}"
export STANDALONE="${usage_standalone}"

services_file="${MISE_PROJECT_ROOT}/.devcontainer/docker-compose.yml"
shell_file="${MISE_PROJECT_ROOT}/.mise/tasks/e2e/support/docker-compose-ecosystem-shell.yml"
compose_files="-f ${shell_file} -f ${services_file}"

if [[ "${STANDALONE}" == "true" ]]; then
  export RAILS_ENV="standalone"
else
  export RAILS_ENV="production"
fi

if [[ "${PROXY_ENABLED}" == "true" ]]; then
  proxy_file="${MISE_PROJECT_ROOT}/.mise/tasks/e2e/support/docker-compose-ecosystem-shell-proxy.yml"
  compose_files="${compose_files} -f ${proxy_file}"

  export PROXY_IMAGE="$(proxy_image)"
  info "Using proxy image: ${PROXY_IMAGE}"

  if [[ -n "${SETTINGS__GITHUB_ACCESS_TOKEN}" ]]; then
    export GITHUB_TOKEN_CONFIGURED="true"
  else
    export GITHUB_TOKEN_CONFIGURED="false"
  fi
fi

compose_cmd="docker-compose ${compose_files} --project-name standalone-shell"

cleanup() {
  echo ""
  info "Cleaning up containers"
  $compose_cmd down --remove-orphans
  echo ""
  success "Environment shut down successfully"
  exit 0
}

trap cleanup EXIT

info "Building ecosystem $ECOSYSTEM image"
$compose_cmd build --pull

echo ""
info "Starting service containers"
info "==> Pulling latest images"
$compose_cmd pull postgres

if [[ "${PROXY_ENABLED}" == "true" ]]; then
  info "==> Pulling proxy image"
  $compose_cmd pull proxy
fi

info "==> Starting postgres"
scale_args="--scale setup=0 --scale ecosystem-shell=0 --scale gogs=0 --scale wiremock=0"
if [[ "${PROXY_ENABLED}" == "true" ]]; then
  scale_args="${scale_args} --scale proxy=0"
fi
$compose_cmd up -d --force-recreate --wait ${scale_args}

echo ""
info "Running migrations and dependency install"
$compose_cmd run --rm setup

if [[ "${PROXY_ENABLED}" == "true" ]]; then
  echo ""
  info "Generating credential proxy configuration via rails runner"
  proxy_output=$($compose_cmd run --rm \
    -e SETTINGS__GITLAB_ACCESS_TOKEN="${SETTINGS__GITLAB_ACCESS_TOKEN}" \
    -e SETTINGS__GITHUB_ACCESS_TOKEN="${SETTINGS__GITHUB_ACCESS_TOKEN}" \
    setup bundle exec rails runner \
    'config = Dependabot::Proxy::Context.call(
      credentials: Credentials.call(nil, with_secrets: true),
      registries: []
    )
    puts "PROXY_CONFIG=#{Base64.strict_encode64(config.config_json)}"
    puts "PROXY_CA_CERT=#{Base64.strict_encode64(config.ca_cert)}"')

  export PROXY_CONFIG=$(echo "$proxy_output" | grep '^PROXY_CONFIG=' | cut -d= -f2-)
  export PROXY_CA_CERT=$(echo "$proxy_output" | grep '^PROXY_CA_CERT=' | cut -d= -f2-)

  if [[ -z "${PROXY_CONFIG}" ]]; then
    error "Failed to generate proxy configuration"
    exit 1
  fi

  success "Proxy configuration generated"
fi

echo ""
info "Starting interactive shell"
$compose_cmd run --rm --interactive ecosystem-shell bash
