#!/bin/bash

# Script for image release on CI
#
set -e

source "$(dirname "$0")/utils.sh"

release_version="$(echo $CI_COMMIT_TAG | grep -oP 'v\K[0-9.]+(-alpha\.\d+)?')"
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
)

function tag_and_push() {
  destination=$1
  separator=$2

  log_info "Pushing core image"
  skopeo copy -q "docker://$APP_IMAGE" "docker://$destination:$release_version"
  skopeo copy -q "docker://$APP_IMAGE" "docker://$destination:latest"
  log_success "Pushed '$destination:$release_version' successfully"

  log_info "Pushing updater images"
  for ecosystem in "${ecosystems[@]}"; do
    local app_image="${CI_REGISTRY_IMAGE}/dev/${ecosystem}:${CURRENT_TAG}"
    local release_image="${destination}${separator}${ecosystem}"

    skopeo copy -q "docker://$app_image" "docker://$release_image:$release_version"
    skopeo copy -q "docker://$app_image" "docker://$release_image:latest"
    log_success "Pushed '$release_image:$release_version' successfully"
  done
}

log_with_header "Tagging and pushing releases to dockerhub"
tag_and_push "$DOCKERHUB_IMAGE" "-"

log_with_header "Tagging and pushing release to gitlab registry"
tag_and_push "$GITLAB_IMAGE" "/"
