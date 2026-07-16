# Obsolete merge request cleanup

When a dependency becomes current—for example, after a manual update or another merged MR—the application closes open
merge requests previously created for that dependency. No configuration is required.

This differs from [closing outdated merge requests](superseded.md), which closes an older merge request after a newer
version request replaces it.

## Service mode

The application queries its database for open merge requests with the same dependency name and directory. Before
closing one, it synchronizes the stored state with GitLab in case a webhook missed a state change.

## Standalone mode

Without a database, the application searches the GitLab API for merge requests using the `scope: created_by_me` filter.
It matches titles against the dependency name while accounting for grouped dependencies and directory suffixes.

Because the search includes only merge requests created by the current token owner, rotating the GitLab access token to
a different user prevents cleanup of older requests.
