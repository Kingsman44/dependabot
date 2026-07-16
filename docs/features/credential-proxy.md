# Credential proxy

Updater containers execute arbitrary package manager code, including install scripts and build hooks. Passing GitLab or
GitHub access tokens and private registry passwords directly to an updater would allow compromised package code to
exfiltrate them.

The credential proxy isolates secrets from the updater. A proxy sidecar stores the credentials and injects them into
outgoing requests, while the updater container has no direct access to the secrets.

The credential proxy is enabled by default.

## Custom SSL certificates

When a self-hosted GitLab instance uses a [custom SSL certificate](../config/custom-certificates.md), the proxy uses that
certificate for outgoing TLS connections. No additional proxy configuration is required.

## Configuration

| Variable | Default | Description |
| --- | --- | --- |
| `SETTINGS__PROXY_IMAGE` | `andrcuns/dependabot-proxy:latest` | Docker image used for the proxy container. |
