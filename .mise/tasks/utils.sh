#!/bin/bash

function error() {
  echo -e "\033[1;31m$1\033[0m"
}

function success() {
  echo -e "\033[1;32m$1\033[0m"
}

function info() {
  echo -e "\033[1;34m$1\033[0m"
}

function warn() {
  echo -e "\033[1;33m$1\033[0m"
}

function title() {
  length=$(echo "$1" | awk '{print length}')
  delimiter=$(head -c $length </dev/zero | tr '\0' "${2:-=}")

  echo -e "\033[1;35m$delimiter\033[0m"
  echo -e "\033[1;35m$1\033[0m"
  echo -e "\033[1;35m$delimiter\033[0m"
}

function section_start() {
  echo -e "\e[0Ksection_start:`date +%s`:${1}[collapsed=true]\r\e[0K${2}"
}

function section_end() {
  echo -e "\e[0Ksection_end:`date +%s`:${1}\r\e[0K"
}

function proxy_image() {
  local values_file="${MISE_PROJECT_ROOT}/config/configs/proxy/values.yaml"
  local repo tag

  repo=$(awk '/repository:/ {print $2}' "$values_file")
  tag=$(awk '/tag:/ {print $2}' "$values_file")
  echo "${repo}:${tag}"
}

function dependabot_version() {
  echo "$(awk '/^    dependabot-omnibus \([0-9.]+\)/ {print $2; exit}' Gemfile.lock | sed 's/[()]//g')"
}

function setup_buildx() {
  docker context create builder
  docker buildx create --use --bootstrap builder
}

function docker_login() {
  echo "$CI_REGISTRY_PASSWORD" | docker login -u $CI_REGISTRY_USER --password-stdin $CI_REGISTRY
}

function setup_git() {
  local ref=${CI_MERGE_REQUEST_SOURCE_BRANCH_NAME:-$CI_COMMIT_BRANCH}

  title "Setting up git for local operations"

  info "Checking if GIT_PUSH_TOKEN is present"
  if [ -z "${GIT_PUSH_TOKEN:-}" ]; then
    error "GIT_PUSH_TOKEN is not present!"
    error "Please create project access token with write_repository permissions and add GIT_PUSH_TOKEN variable in your GitLab project CI/CD settings"
    exit 1
  else
    success "GIT_PUSH_TOKEN is present"
  fi

  info "Setting up git user"
  local user_name="${1}"
  local user_email="${2}"

  if [ -z "${user_email}" ]; then
    warn "Git user email is not set!"
    warn "Using default email 'ci@example.com'"
    warn "You may need to remove valid user validation under 'Repository > Push rules' settings"
    user_email="ci@example.com"
  fi
  git config --global user.name "$user_name"
  git config --global user.email "$user_email"
  success "Successfully set git user to '$user_name <$user_email>'"

  info "Setting origin to 'gitlab.com/${CI_MERGE_REQUEST_SOURCE_PROJECT_PATH:-$CI_PROJECT_PATH}'"
  git remote set-url origin "https://git-push-token:${GIT_PUSH_TOKEN}@gitlab.com/${CI_MERGE_REQUEST_SOURCE_PROJECT_PATH:-$CI_PROJECT_PATH}.git"
  success "Successfully set origin"

  info "Fetching origin and checking out branch"
  git fetch --no-tags && git checkout $ref
  success "Successfully configured git and set current branch to '$ref'"
}
