# frozen_string_literal: true

module Container
  # Container runner class responsible for executing task in a container
  #
  class Orchestrator < ApplicationService
    include ServiceModeConcern

    def initialize(project_name:, package_ecosystem:, task_name:, task_args:, directory: nil, config_name: nil)
      @project_name = project_name
      @package_ecosystem = package_ecosystem
      @task_name = task_name
      @task_args = task_args
      @directory = directory
      @config_name = config_name
    end

    def call
      run_compose_task
    end

    private

    attr_reader :project_name, :package_ecosystem, :task_name, :task_args, :directory, :config_name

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
        registries: configuration.allowed_registries(allowed_registries_pattern, with_secrets: true)
      )
    end

    # Allowed registries for current task
    #
    # @return [String, Array]
    def allowed_registries_pattern
      find_by = { package_ecosystem: package_ecosystem, directory: directory, name: config_name }.compact
      log(:debug, "Performing registry lookup with parameters: #{find_by}")
      registries = configuration.entries(**find_by).flat_map { |entry| entry[:registries] }.uniq
      allowed = registries.include?("*") ? "*" : registries
      msg = if configuration.registries.empty?
              "No registries configured for dependency proxy, not passing any credentials"
            elsif allowed.empty?
              "Passing credentials for no registries to dependency proxy (none matched current job configuration)"
            elsif allowed == "*"
              "Passing credentials for all registries to dependency proxy"
            else
              "Passing credentials for registries #{allowed.join(', ')} to dependency proxy"
            end
      log(:debug, msg)

      allowed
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
