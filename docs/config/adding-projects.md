# Adding projects

Register a project before the application can update its dependencies. Registration creates the project's scheduled
update jobs. You can register projects automatically or manually.

See [Project registration](./environment.md#project-registration) for the related environment variables.

When automatic webhook creation is enabled with `SETTINGS__CREATE_PROJECT_HOOK`—the default—the GitLab access token
owner must have at least the Maintainer role.

## Automatic registration

### Scheduled registration job

Set `SETTINGS__PROJECT_REGISTRATION` to `automatic` to create a scheduled job that scans every project in which the
GitLab access token owner has at least the Developer role. The job registers projects with valid configuration files,
synchronizes changed configurations, and updates job schedules when cron expressions change.

Use `SETTINGS__PROJECT_REGISTRATION_ALLOW_PATTERN` and `SETTINGS__PROJECT_REGISTRATION_IGNORE_PATTERN` to control which
projects are eligible. Set the job's cron expression with `SETTINGS__PROJECT_REGISTRATION_CRON`.

### System webhook

The `/api/v2/hooks/system/project_registration` endpoint listens for these
[system hook](https://docs.gitlab.com/ee/system_hooks/system_hooks.html) events:

- `project_create`
- `project_destroy`
- `project_rename`
- `project_transfer`

The endpoint automatically registers, updates, or removes the affected project.

## Manual registration

### UI

Select **New project** on the Projects page.

### API

Use the [`POST /api/v2/projects` endpoint](../api/reference.md#add-project).

### Rake task

Use the [`dependabot:register` Rake task](../administration/rake.md#register-a-single-project).
