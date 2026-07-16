# Self-signed certificates

To connect to a GitLab instance that uses a self-signed certificate, provide the certificate file through the setting
for your deployment method.

## Standalone mode

### CI/CD component

When using the [standalone CI/CD component](https://gitlab.com/dependabot-gitlab/dependabot-standalone), set the
`gitlab_ssl_cert_file` input to the certificate path:

```yaml
include:
  - component: gitlab.com/dependabot-gitlab/dependabot-standalone/template@~latest
    inputs:
      gitlab_access_token: gitlab-access-token
      github_access_token: github-access-token
      gitlab_ssl_cert_file: /path/to/certificate.pem
```

Alternatively, set `SSL_CERT_FILE` in the job definition:

```yaml
dependabot-gitlab:
  ...
  variables:
    SSL_CERT_FILE: /path/to/certificate.pem
```

### `dbot-gitlab`

Pass the certificate path to [dbot-gitlab](https://gitlab.com/dependabot-gitlab/dbot-cli) with the
`--ssl-cert-file` option.

## Docker Compose

Set `GITLAB_SSL_CERT_FILE` to the certificate path:

```bash
export GITLAB_SSL_CERT_FILE=/path/to/certificate.pem
docker compose up
```

## Kubernetes

See the Helm chart [values reference](https://gitlab.com/dependabot-gitlab/chart#values) for certificate configuration.
