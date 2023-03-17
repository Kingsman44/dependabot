#/bin/bash

# Build script for image building on CI

set -e

source "$(dirname "$0")/utils.sh"

core_version="$(dependabot_version)"
image="$CI_REGISTRY_IMAGE/dev"
latest_tag="${LATEST_TAG:-${CI_COMMIT_REF_SLUG}-latest}"
images="${image}:${CURRENT_TAG},${image}:${latest_tag}"

core_image="registry.gitlab.com/dependabot-gitlab/dependabot/core:v${core_version}"

log_with_header "Building image '${image}:${CURRENT_TAG}'"
buildctl --addr "tcp://buildkit:1234" build \
  --frontend dockerfile.v0 \
  --local context=. \
  --local dockerfile=. \
  --opt platform="$BUILD_PLATFORM" \
  --opt build-arg:COMMIT_SHA="$CI_COMMIT_SHA" \
  --opt build-arg:PROJECT_URL="$CI_PROJECT_URL" \
  --opt build-arg:VERSION="${CI_COMMIT_TAG:-$CURRENT_TAG}" \
  --opt build-arg:CORE_IMAGE="$core_image" \
  --import-cache type=registry,ref="${image}:latest" \
  --import-cache type=registry,ref="${image}:${latest_tag}" \
  --export-cache type=inline \
  --output type=image,\"name="$images"\",push=true
