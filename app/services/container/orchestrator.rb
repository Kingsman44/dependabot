# frozen_string_literal: true

module Container
  # Container runner class responsible for executing updater commands.
  class Orchestrator < ApplicationService
    def initialize(run:)
      @run = run
      @command = "update_files"
    end

    def call
      validate_registry_auth_mode!
      log(:debug, "Running #{UpdaterConfig.deploy_mode} task for run_id: #{run.id}")
      runner_class.call(**base_args, **proxy_args, **runner_args)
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
      resolution = registry_auth_resolution
      registry_credentials = if resolution
                               configuration.allowed_registries(
                                 allowed_registries_pattern,
                                 metadata: false,
                                 resolved_auth: resolution.credentials
                               )
                             else
                               configuration.allowed_registries(allowed_registries_pattern, metadata: false)
                             end

      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(project.gitlab_access_token, metadata: false),
        registries: registry_credentials
      )
    end

    def registry_auth_resolution
      return @registry_auth_resolution if defined?(@registry_auth_resolution)

      selected = configuration.registries.oidc_registries(allowed_registries_pattern)
      @registry_auth_resolution = if selected.empty?
                                    nil
                                  else
                                    RegistryAuth::Resolver.call(project_name: project.name, registries: selected)
                                  end
    end

    def validate_registry_auth_mode!
      selected = configuration.registries.oidc_registries(allowed_registries_pattern)
      return if selected.empty?
      unless runner_class.supports_registry_auth?
        raise RegistryAuth::UnsupportedModeError,
              "OIDC registry authentication requires a backend with credential deadline enforcement"
      end
      return if credential_proxy_enabled?

      raise RegistryAuth::UnsupportedModeError, "OIDC registry authentication requires the credential proxy"
    end

    def proxy_args
      return {} unless credential_proxy_enabled?

      args = { proxy_config: proxy_config }
      deadline = registry_auth_resolution&.deadline_monotonic
      args[:credential_deadline_monotonic] = deadline if deadline
      args
    end

    # Allowed registries for current task
    #
    # @return [String, Array]
    def allowed_registries_pattern
      return @allowed_registries_pattern if defined?(@allowed_registries_pattern)

      registries = Array(update_job.config_entry[:registries]).uniq
      allowed = registries.include?("*") ? "*" : registries
      log_allowed_registries(allowed)
      @allowed_registries_pattern = allowed
    end

    def log_allowed_registries(allowed)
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

    def runner_class
      case UpdaterConfig.deploy_mode
      when UpdaterConfig::K8S_DEPLOYMENT then Kubernetes::Runner
      when UpdaterConfig::COMPOSE_DEPLOYMENT then Compose::Runner
      else raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
      end
    end

    def runner_args
      UpdaterConfig.compose_deployment? ? { secret_env_vars: secret_env_vars } : {}
    end
  end
end
