# Obsolete merge request cleanup

::: warning
This feature is currently under development and not supported in v7.
:::

When a dependency becomes current, for example after a manual update or another merged MR, the application closes open
merge requests previously created for that dependency. No configuration is required.

This differs from [closing outdated merge requests](superseded.md), which closes an older merge request after a newer
version request replaces it.
