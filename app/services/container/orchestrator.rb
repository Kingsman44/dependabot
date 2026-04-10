# frozen_string_literal: true

module Container
  # Container runner class responsible for executing task in a container specific to deployment type
  #
  class Orchestrator < ApplicationService
    def initialize(project:, package_ecosystem:, task_name:, task_args:)
      @project = project
      @package_ecosystem = package_ecosystem
      @task_name = task_name
      @task_args = task_args
    end

    def call
      case UpdaterConfig.deploy_mode
      when UpdaterConfig::K8S_DEPLOYMENT
        raise("Kubernetes deployment is not yet supported")
      when UpdaterConfig::COMPOSE_DEPLOYMENT
        run_compose_task
      when UpdaterConfig::TEST_DEPLOYMENT
        run_rake_task
      else
        raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
      end
    end

    private

    attr_reader :project, :package_ecosystem, :task_name, :task_args

    # Base task runner arguments
    #
    # @return [Hash]
    def base_args
      @base_args ||= {
        project_name: project.name,
        package_ecosystem: package_ecosystem,
        task_name: task_name,
        task_args: task_args
      }
    end

    # Proxy config from project credentials and registries
    #
    # @return [Dependabot::Proxy::Config]
    def proxy_config
      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(project.gitlab_access_token, with_secrets: true),
        registries: project.configuration.allowed_registries("*", with_secrets: true),
        custom_cert: custom_cert_content
      )
    end

    # Env var names to strip from updater container when proxy is enabled
    #
    # @return [Array<String>]
    def proxy_deny_vars
      [
        *CredentialsConfig.config_attributes.map { |attr| "#{CredentialsConfig.env_prefix}_#{attr}".upcase },
        *project.configuration.registries.secret_env_var_names
      ]
    end

    # Run task container in compose deployment
    #
    # @return [void]
    def run_compose_task
      return Compose::Runner.call(**base_args) unless UpdaterConfig.credential_proxy_enabled?

      Compose::Runner.call(**base_args, proxy_config: proxy_config, deny_vars: proxy_deny_vars)
    end

    def run_rake_task
      Rake::Runner.call(**base_args)
    end

    # Read custom SSL certificate file content if present
    #
    # @return [String, nil]
    def custom_cert_content
      cert_file = ENV["SSL_CERT_FILE"]
      return unless cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)

      File.read(cert_file)
    end
  end
end
