# Credential proxy

When dependency updates run, updater containers execute arbitrary package manager code (install scripts, build hooks, etc.). By default, credentials such as GitLab/GitHub access tokens and private registry passwords are passed directly to these containers as environment variables. A compromised or malicious package could potentially exfiltrate these credentials.

The credential proxy isolates sensitive credentials from the updater container. A proxy sidecar runs alongside the updater and holds all credentials. The updater has no direct access to tokens or registry passwords — instead, all outgoing network traffic is routed through the proxy, which injects the appropriate credentials on behalf of the updater.

The credential proxy is enabled by default.

## Custom SSL certificates

If a [custom SSL certificate](../config/custom-certificates.md) is configured for a self-hosted GitLab instance, the proxy handles outgoing TLS connections using that certificate. No additional configuration is needed — existing SSL setup continues to work with the proxy enabled.

## Configuration

| Variable                             | Default                            | Description                                     |
| ------------------------------------ | ---------------------------------- | ----------------------------------------------- |
| `SETTINGS__CREDENTIAL_PROXY_ENABLED` | `true`                             | Enable the credential proxy                     |
| `SETTINGS__PROXY_IMAGE`              | `andrcuns/dependabot-proxy:latest` | Docker image used for the proxy container       |
| `SETTINGS__PRINT_PROXY_LOGS`         | `false`                            | Print proxy logs at info level instead of debug |

See [environment variables](../config/environment.md#updater) for the full list of updater-related settings.

## Disabling

To disable the credential proxy, remove or set `SETTINGS__CREDENTIAL_PROXY_ENABLED` to `false`. No cleanup is required — the proxy leaves no persistent state.
