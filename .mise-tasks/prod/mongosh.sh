#!/usr/bin/env bash

#MISE description="Run MongoDB Shell (mongosh) in mongodb helm deployment"
#USAGE flag "--helm-release-name <release_name>" help="Helm release name for MongoDB" default="dependabot-gitlab"
#USAGE flag "--namespace <namespace>" help="Kubernetes namespace where MongoDB is deployed" default="dependabot"
#USAGE flag "--database <database>" help="Database name to connect to" default="dependabot"

set -e

source "${MISE_PROJECT_ROOT}/.mise-tasks/utils.sh"

release="${usage_helm_release_name}"
namespace="${usage_namespace}"
database="${usage_database}"

username="root"
password="$(kubectl get secret ${release}-mongodb -n ${namespace} -o jsonpath='{.data.mongodb-root-password}' | base64 -d)"

title "Forwarding mongodb connection to localhost"
kubectl port-forward -n ${namespace} svc/${release}-mongodb 27017:27017 > /dev/null 2>&1 &
PORT_FORWARD_PID=$!

cleanup() {
  if [ -n "${PORT_FORWARD_PID:-}" ] && kill -0 "$PORT_FORWARD_PID" 2>/dev/null; then
    info "Stopping port-forward (PID: $PORT_FORWARD_PID)"
    kill "$PORT_FORWARD_PID" 2>/dev/null || true
    wait "$PORT_FORWARD_PID" 2>/dev/null || true
    success "finished!"
  fi
}

trap cleanup EXIT INT TERM

info "Waiting for port-forward to be ready..."
sleep 2

if ! kill -0 "$PORT_FORWARD_PID" 2>/dev/null; then
    error "Port-forward failed to start"
    exit 1
fi

title "Starting mongosh interactive shell"
docker run -it --rm --network host mongo:latest mongosh "mongodb://${username}:${password}@localhost:27017/${database}?authSource=admin"
