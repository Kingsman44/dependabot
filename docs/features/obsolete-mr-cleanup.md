# Obsolete merge request cleanup

When a dependency is detected as up-to-date (e.g. manually updated or updated via another merged MR), the application automatically closes any open merge requests that were previously created for that dependency. No additional configuration is required.

This feature complements [closing outdated merge requests](superseded.md), which handles the case where a newer version MR replaces an older one.

## Deployed mode

In deployed mode, obsolete merge requests are found by querying the internal database for open merge requests matching the dependency name and directory. Before closing, the application verifies the merge request state is in sync with GitLab to handle cases where webhooks may have missed a state change.

## Standalone mode

In standalone mode (CI-based, no database), obsolete merge requests are found via GitLab API title search using the `scope: created_by_me` filter. Results are matched against the dependency name using a title pattern that handles grouped dependencies and directory suffixes while preventing false matches on similarly named packages.

Since the lookup is scoped to merge requests created by the same user, older merge requests will not be found and closed if the GitLab access token has been rotated to a different user since they were created.
