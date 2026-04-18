# frozen_string_literal: true

module Container
  # Container runner class responsible for executing task in a container
  #
  class Orchestrator < ApplicationService
    include ServiceModeConcern

    def initialize(project_name:, package_ecosystem:, task_name:, task_args:)
      @project_name = project_name
      @package_ecosystem = package_ecosystem
      @task_name = task_name
      @task_args = task_args
    end

    def call
      run_compose_task
    end

    private

    attr_reader :project_name, :package_ecosystem, :task_name, :task_args

    delegate :credential_proxy_enabled?, to: UpdaterConfig

    # Base args for running task container
    #
    # @return [Hash]
    def base_args
      @base_args ||= {
        project_name: project_name,
        package_ecosystem: package_ecosystem,
        task_name: task_name,
        task_args: task_args
      }
    end

    # Project configuration
    #
    # @return [Configuration]
    def configuration
      @configuration ||= Dependabot::Config::Fetcher.call(project_name)
    end

    # Gitlab access token
    #
    # @return [nil]
    def gitlab_access_token
      nil # project specific tokens are not supported in standalone mode
    end

    # Proxy config from project credentials and registries
    #
    # @return [Dependabot::Proxy::Config]
    def proxy_config
      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(gitlab_access_token, with_secrets: true),
        registries: configuration.allowed_registries("*", with_secrets: true)
      )
    end

    # Env var names to strip from updater container when proxy is enabled
    #
    # @return [Array<String>]
    def secret_env_vars
      [
        *CredentialsConfig.config_attributes.map { |attr| "#{CredentialsConfig.env_prefix}_#{attr}".upcase },
        *configuration.registries.secret_env_var_names
      ]
    end

    # Run task container in compose deployment
    #
    # @return [void]
    def run_compose_task
      return Compose::Runner.call(**base_args, secret_env_vars: secret_env_vars) unless credential_proxy_enabled?

      Compose::Runner.call(**base_args, proxy_config: proxy_config, secret_env_vars: secret_env_vars)
    end
  end
end
