# Merge request commands

::: warning
Merge request commands are not available in standalone mode.
:::

Commands require configured [webhooks](../config/webhooks.md). Set the command prefix with
[`SETTINGS__COMMANDS_PREFIX`](../config/environment.md#application).

## Recreate

Add a `dependabot recreate` comment to recreate the merge request and resolve its merge conflicts.

::: warning
Recreation discards all manually added changes.
:::
