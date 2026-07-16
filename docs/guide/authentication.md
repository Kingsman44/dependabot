# Authentication

The application supports authentication for both the UI and API. Anonymous access is enabled by default. Set
`SETTINGS__ANONYMOUS_ACCESS` to `false` to require authentication.

## Users

When anonymous access is disabled, create at least one user with either of these methods:

- The [`dependabot:create_user` Rake task](../administration/rake.md#create-or-update-a-user)
- The [`POST /api/v2/users` API endpoint](../api/reference.md#add-user)

Users can authenticate to both the UI and API with the same credentials.

### User roles

The application supports two roles:

- `admin` — full UI and API access, including creating and removing projects and triggering updates
- `viewer` — read-only UI and API access, including viewing projects and update results
