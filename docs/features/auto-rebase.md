# Automatic rebasing

Automatic rebasing updates dependency merge requests and recreates requests that have conflicts. Configure the behavior
with [`rebase-strategy`](../config/configuration.md#rebase-strategy).

## Behavior by mode

### Service mode

With [webhooks](../config/webhooks.md) configured, merging one dependency update triggers updates for other open merge
requests in the same package ecosystem according to the configured strategy.

### Standalone mode

Standalone mode rebases or recreates merge requests during the next scheduled dependency update run.
