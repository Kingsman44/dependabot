# frozen_string_literal: true

module Container
  # Container runner class responsible for executing updater commands.
  class Orchestrator < ApplicationService
    def initialize(run:)
      @run = run
      @command = "update_files"
    end

    def call
      case UpdaterConfig.deploy_mode
      when UpdaterConfig::K8S_DEPLOYMENT then run_kubernetes_task
      when UpdaterConfig::COMPOSE_DEPLOYMENT then run_compose_task
      else raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
      end
    end

    private

    attr_reader :run, :command

    delegate :credential_proxy_enabled?, to: UpdaterConfig

    # Base args for running task container
    #
    # @return [Hash]
    def base_args
      @base_args ||= {
        command: command,
        run: run,
        internal_api_url: "#{AppConfig.internal_api_url}/api/internal"
      }
    end

    def update_job
      @update_job ||= run.job
    end

    def project
      @project ||= update_job.project
    end

    def package_ecosystem
      update_job.package_ecosystem
    end

    def directory
      update_job.directory
    end

    def config_name
      update_job.name
    end

    # Project configuration
    #
    # @return [Configuration]
    def configuration
      @configuration ||= project.configuration || raise("Missing project configuration for #{project.name}")
    end

    # Proxy config from project credentials and registries
    #
    # @return [Dependabot::Proxy::Config]
    def proxy_config
      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(project.gitlab_access_token, metadata: false),
        registries: configuration.allowed_registries(allowed_registries_pattern, metadata: false)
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
      log(:debug, "Running compose task for run_id: #{run.id}")
      return Compose::Runner.call(**base_args, secret_env_vars: secret_env_vars) unless credential_proxy_enabled?

      Compose::Runner.call(**base_args, proxy_config: proxy_config, secret_env_vars: secret_env_vars)
    end

    # Run task in kubernetes environment
    #
    # @return [void]
    def run_kubernetes_task
      log(:debug, "Running kubernetes task for run_id: #{run.id}")
      return Kubernetes::Runner.call(**base_args) unless credential_proxy_enabled?

      Kubernetes::Runner.call(**base_args, proxy_config: proxy_config)
    end
  end
end
