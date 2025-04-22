#!/bin/bash

# Script for image release on CI
#
set -e

source "$(dirname "$0")/utils.sh"

if [ "$NIGHTLY_BUILD" = "true" ]; then
  export release_version="nightly"
else
  export release_version="$(echo $CI_COMMIT_TAG | grep -oP 'v\K[0-9.]+(-alpha\.\d+)?')"
fi

ecosystems=(
  bundler
  npm
  gomod
  pip
  docker
  composer
  pub
  cargo
  nuget
  maven
  gradle
  mix
  terraform
  elm
  gitsubmodule
  swift
  devcontainers
  docker-compose
  bun
  dotnet-sdk
  uv
  helm
)

function skopeo_copy() {
  skopeo copy --multi-arch all --retry-times 6 "docker://$1" "docker://$2"
}

function copy_ecosystem() {
  set -e

  local destination=$1
  local ecosystem=$2

  local app_image="${APP_IMAGE_NAME}/${ecosystem}:${CURRENT_TAG}"
  local release_image="${destination}-${ecosystem}"

  echo "Pushing ${ecosystem} updater image"
  skopeo_copy "$app_image" "$release_image:$release_version"
  [ "$NIGHTLY_BUILD" = "true" ] && log "Skipping latest tag for nightly build" || skopeo_copy "$app_image" "$release_image:latest"
}

function tag_and_push() {
  local destination=$1

  log_info "Pushing core image"
  skopeo_copy "$APP_IMAGE" "$destination:$release_version"
  [ "$NIGHTLY_BUILD" = "true" ] && log "Skipping latest tag for nightly build" || skopeo_copy "$APP_IMAGE" "$destination:latest"

  log_info "Pushing ecosystem images"
  parallel --keep-order copy_ecosystem "$destination" ::: "${ecosystems[@]}"
}

export -f skopeo_copy
export -f copy_ecosystem
export -f log_info
export -f log_success
export -f log

log_with_header "Tagging and pushing release to dockerhub"
tag_and_push "$DOCKERHUB_IMAGE"

log_with_header "Tagging and pushing release to github registry"
tag_and_push "$GITHUB_IMAGE"
