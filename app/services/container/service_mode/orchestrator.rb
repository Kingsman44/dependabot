# frozen_string_literal: true

module Container
  module ServiceMode
    # :reek:ModuleInitialize

    # Concern for containerized task execution for different deployment modes
    #
    module Orchestrator
      def initialize(project:, package_ecosystem:, task_name:, task_args:, directory: nil, config_name: nil)
        @project = project
        @package_ecosystem = package_ecosystem
        @task_name = task_name
        @task_args = task_args
        @directory = directory
        @config_name = config_name
      end

      def call
        case UpdaterConfig.deploy_mode
        when UpdaterConfig::K8S_DEPLOYMENT
          run_kubernetes_task
        when UpdaterConfig::COMPOSE_DEPLOYMENT
          run_compose_task
        when UpdaterConfig::TEST_DEPLOYMENT
          run_rake_task
        else
          raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
        end
      end

      private

      attr_reader :project

      # Project name
      #
      # @return [String]
      def project_name
        project.name
      end

      # Gitlab access token
      #
      # @return [String, nil]
      def gitlab_access_token
        project.gitlab_access_token
      end

      # Project configuration
      #
      # @return [Configuration]
      def configuration
        project.configuration
      end

      # Env var names to strip from updater container when proxy is enabled
      #
      # @return [Array<String>]
      def proxy_deny_vars
        [
          *CredentialsConfig.config_attributes.map { |attr| "#{CredentialsConfig.env_prefix}_#{attr}".upcase },
          *configuration.registries.secret_env_var_names
        ]
      end

      # Run task in kubernetes environment
      #
      # @return [void]
      def run_kubernetes_task
        return Kubernetes::Runner.call(**base_args) unless credential_proxy_enabled?

        Kubernetes::Runner.call(**base_args, proxy_config: proxy_config)
      end

      # Run basic rake task
      #
      # @return [void]
      def run_rake_task
        Rake::Runner.call(**base_args)
      end
    end
  end
end
