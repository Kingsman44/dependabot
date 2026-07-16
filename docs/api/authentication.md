# Authentication

The API uses [Basic authentication](https://en.wikipedia.org/wiki/Basic_access_authentication). Authentication is
required when [`SETTINGS__ANONYMOUS_ACCESS`](../config/environment.md#application) is set to `false`.

Create a user with either of these methods:

- The [`dependabot:create_user` Rake task](../administration/rake.md#create-or-update-a-user)
- The [`POST /api/v2/users` endpoint](../api/reference.md#add-user)

Send the username and password in the `Authorization` header:

```sh
curl -H "Content-Type: application/json" -H "Authorization: Basic $(echo -n 'username:password' | base64)" https://example.com/api/v2/projects
```
