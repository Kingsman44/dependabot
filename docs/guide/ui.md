# UI

The UI is available from the application root, such as `http://localhost:3000/`. The Projects page is available at
`http://localhost:3000/projects` and supports these operations:

- View projects and update jobs
- View logs from the latest update run
- Add or remove projects
- Synchronize project configuration
- Trigger dependency update jobs
- Enable or disable update jobs

## Add a project

Select **New project** and enter the full project path in `namespace/project_name` format. You can also provide a
project-scoped access token for creating dependency update merge requests.

## Update a project

Adding a project that already exists in `dependabot-gitlab` updates its saved configuration. A newly provided
project-scoped access token replaces the existing token, and the application synchronizes the project configuration
from the repository.
