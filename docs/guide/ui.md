# UI

UI is served at the index page of application, like `http://localhost:3000/`.

Main projects page is served at `http://localhost:3000/projects` and following functions are supported:

- Table view of all projects and update jobs
- Viewing last update run logs
- Adding new project
- Removing project
- Syncing project configuration
- Triggering dependency update jobs
- Enabling/disabling update jobs

## New Project

To add a new project, `New project` button is used. A project name (in format `namespace/project_name`) is required. Optionally, a project scoped access token can be set which will be used for dependency update merge request creation.

### Updating projects

When using `New project` button to add a project that already exists in Dependabot-GitLab, the existing project will be updated. If a project scoped access token is provided, it will replace the existing one. The project configuration will be re-synced from the repository.
