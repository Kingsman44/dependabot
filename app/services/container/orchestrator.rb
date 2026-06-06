# frozen_string_literal: true

module Container
  # Container runner class responsible for executing updater commands.
  class Orchestrator < ApplicationService
    DEFAULT_JOB_PATH = "/tmp/dependabot/job.json"

    def initialize(run:, package_ecosystem:, command:, project: nil, project_name: nil, directory: nil,
                   config_name: nil)
      @run = run
      @project = project
      @project_name = project&.name || project_name
      @package_ecosystem = package_ecosystem
      @command = command
      @directory = directory
      @config_name = config_name
    end

    def call
      return run_compose_task if AppConfig.standalone?

      case UpdaterConfig.deploy_mode
      when UpdaterConfig::K8S_DEPLOYMENT then run_kubernetes_task
      when UpdaterConfig::COMPOSE_DEPLOYMENT then run_compose_task
      when UpdaterConfig::TEST_DEPLOYMENT then run_rake_task
      else raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
      end
    end

    private

    attr_reader :run, :project, :project_name, :package_ecosystem, :command, :directory, :config_name

    delegate :credential_proxy_enabled?, to: UpdaterConfig

    # Base args for running task container
    #
    # @return [Hash]
    def base_args
      @base_args ||= {
        project_name: project_name,
        package_ecosystem: package_ecosystem,
        command: command,
        env_vars: env_vars
      }
    end

    # Upstream updater environment variables
    #
    # @return [Hash]
    def env_vars
      @env_vars ||= {
        "DEPENDABOT_JOB_ID" => run.id.to_s,
        "DEPENDABOT_JOB_TOKEN" => run.job_token,
        "DEPENDABOT_API_URL" => AppConfig.internal_api_url,
        "DEPENDABOT_JOB_PATH" => DEFAULT_JOB_PATH
      }.merge(standalone_env_vars)
    end

    # Standalone job-json environment variables
    #
    # @return [Hash]
    def standalone_env_vars
      return {} unless AppConfig.standalone?

      {
        "STANDALONE_PROJECT_NAME" => project_name,
        "STANDALONE_PACKAGE_ECOSYSTEM" => package_ecosystem,
        "STANDALONE_DIRECTORY" => directory,
        "STANDALONE_CONFIG_NAME" => config_name
      }.compact
    end

    # Project configuration
    #
    # @return [Configuration]
    def configuration
      @configuration ||= project&.configuration || Dependabot::Config::Fetcher.call(project_name)
    end

    # Gitlab access token
    #
    # @return [String, nil]
    def gitlab_access_token
      project&.gitlab_access_token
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
      log(:debug, registries_message(allowed))

      allowed
    end

    # @param allowed [String, Array]
    # @return [String]
    def registries_message(allowed)
      if configuration.registries.empty?
        return "No registries configured for dependency proxy, not passing any credentials"
      end
      if allowed.empty?
        return "Passing credentials for no registries to dependency proxy (none matched current job configuration)"
      end
      return "Passing credentials for all registries to dependency proxy" if allowed == "*"

      "Passing credentials for registries #{allowed.join(', ')} to dependency proxy"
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

    # Run task in kubernetes environment
    #
    # @return [void]
    def run_kubernetes_task
      return Kubernetes::Runner.call(**base_args) unless credential_proxy_enabled?

      Kubernetes::Runner.call(**base_args, proxy_config: proxy_config)
    end

    # Run updater command locally in test mode
    #
    # @return [void]
    def run_rake_task
      Rake::Runner.call(**base_args)
    end
  end
end
