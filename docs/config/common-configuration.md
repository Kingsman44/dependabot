# Common configuration

App supports base configuration template which can define common configuration options and merge them with project specific configuration options.

Path for base configuration file is configured via `SETTINGS__CONFIG_BASE_FILENAME` environment variable described in [configuration file](./environment.md#configuration-file) section.

Base configuration supports same values as the project specific `dependabot.yml` with the difference that [`update-options`](./configuration.md#common-update-options) key has to be used instead of [`updates`](./configuration.md#updates) key to define common update options which will be merged into each project's update options.

Project specific options will take precedence over base configuration options. If option exists in both configuration files, project specific option will be used.
