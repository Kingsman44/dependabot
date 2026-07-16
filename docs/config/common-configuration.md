# Common configuration

The application can merge a base configuration template into each project's configuration. Use the template for
options shared by projects with similar update requirements.

Set the base configuration file path with `SETTINGS__CONFIG_BASE_FILENAME`. See
[Configuration file environment variables](./environment.md#configuration-file).

The base file supports the same values as a project-specific `dependabot.yml`, except that it uses the
[`update-options`](./configuration.md#common-update-options) key instead of `updates`. The application merges these
common options into every project update entry.

Project-specific values take precedence. When both files define the same option, the value from the project repository
is used.
