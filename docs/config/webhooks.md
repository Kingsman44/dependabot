# Webhooks

::: warning
Webhooks are not available in standalone mode.
:::

When the application is reachable from GitLab and `SETTINGS__DEPENDABOT_URL` contains its external URL, registering a
project automatically creates its webhook.

## Configuration

See [Webhook environment variables](./environment.md#webhooks) for automatic webhook creation and secret-token settings.

## Add webhooks manually

To configure a webhook manually, use `${dependabot_url}/api/hooks` as the URL and enable these
[GitLab webhook events](https://docs.gitlab.com/ee/user/project/integrations/webhooks.html):

- **Push events** for the default repository branch
- **Merge request events**
- **Comments**
- **Pipeline events**

Replace `${dependabot_url}` with an application URL that the GitLab instance can reach. When the webhook has a secret
token, set the same value in [`SETTINGS__GITLAB_AUTH_TOKEN`](./environment.md#webhooks).
