# Automatic merging

Automatic merging accepts a dependency update merge request after its pipeline succeeds.

## Requirements

- Enable [merge request pipelines](https://docs.gitlab.com/ee/ci/pipelines/merge_request_pipelines.html) for the project.
- Ensure that the GitLab access token owner can merge.
- Configure every required approval.
- In service mode, configure [webhooks](../config/webhooks.md) for reliable pipeline event handling.

## Behavior by mode

In service mode with webhooks, the application reacts to successful pipeline events and merges eligible requests.
Without webhooks, it falls back to GitLab's **Set auto-merge** option.

::: warning
Standalone mode also uses **Set auto-merge**. GitLab can return `Method Not Allowed` when the pipeline has not started,
so automatic merging is not guaranteed without a configured delay.
:::

## Configuration

See the [`auto-merge` configuration](../config/configuration.md#automatic-merge) for merge trains, squashing, delays, and
`allow` or `ignore` rules.
