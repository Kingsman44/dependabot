#!/usr/bin/env bash

#MISE description="Run rails console connected to production postgresql database"
#USAGE flag "--helm-release-name <release_name>" help="Helm release name for PostgreSQL" default="dependabot-gitlab"
#USAGE flag "--namespace <namespace>" help="Kubernetes namespace where PostgreSQL is deployed" default="dependabot"
#USAGE flag "--database <database>" help="Database name to connect to" default="dependabot_gitlab"
#USAGE flag "--secret-key-base <secret_key_base>" help="Secret key base for decrypting secrets"

set -e

source "${MISE_PROJECT_ROOT}/.mise/tasks/utils.sh"

release="${usage_helm_release_name}"
namespace="${usage_namespace}"
database="${usage_database}"
secret_key_base="${usage_secret_key_base}"
local_port="6432"

username="$(kubectl get secret ${release}-postgresql -n ${namespace} -o jsonpath='{.data.user}' | base64 -d)"
password="$(kubectl get secret ${release}-postgresql -n ${namespace} -o jsonpath='{.data.password}' | base64 -d)"

title "Forwarding postgresql connection to localhost"
kubectl port-forward -n ${namespace} svc/${release}-postgresql ${local_port}:5432 >/dev/null 2>&1 &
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

title "Starting rails console"
RAILS_ENV=production \
  DB_HOST="localhost" \
  DB_PORT="${local_port}" \
  DB_NAME="${database}" \
  DB_USERNAME="${username}" \
  DB_PASSWORD="${password}" \
  SECRET_KEY_BASE="${secret_key_base}" \
  bundle exec rails console
