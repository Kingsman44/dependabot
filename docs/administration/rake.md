# Rake tasks

Run administrative [Rake](https://github.com/ruby/rake) tasks from the application's working directory.

Run these commands from `/home/dependabot/app` in a deployed application container.

## Register a single project

Register a project that contains a valid `dependabot.yml` file:

```sh
bundle exec rake 'dependabot:register_project[project_name]'
```

`project_name` accepts one or more space-separated full project paths, such as `dependabot-gitlab/dependabot`.

## Register multiple projects

Register multiple projects that contain valid `dependabot.yml` files:

```sh
bundle exec rake 'dependabot:register[projects]'
```

`projects` is a space-separated list of full project paths, such as `group/project_1 group/project_2`.

## Register with a specific access token

Register a project with a project-specific GitLab access token:

```sh
bundle exec rake 'dependabot:register_project[project_name,access_token]'
```

- `project_name` — full project path, such as `dependabot-gitlab/dependabot`
- `access_token` — [project access token](https://docs.gitlab.com/ee/user/project/settings/project_access_tokens.html)

## Run automatic registration

Trigger the [scheduled registration job](../config/adding-projects.md#scheduled-registration-job):

```sh
bundle exec rake 'dependabot:automatic_registration'
```

## Remove a project

Remove a registered project:

```sh
bundle exec rake 'dependabot:remove[project]'
```

`project` is the full project path, such as `dependabot-gitlab/dependabot`.

## Update the vulnerability database

Update the local vulnerability database used for security updates:

```sh
bundle exec rake 'dependabot:update_vulnerability_db'
```

## Create or update a user

Create a user for the Projects page, or update an existing user's password and role. Valid roles are `admin` and
`viewer`; the default is `admin`.

```sh
bundle exec rake 'dependabot:create_user[username,password,role]'
```

## Delete a user

Delete an existing user:

```sh
bundle exec rake 'dependabot:delete_user[username]'
```
