# frozen_string_literal: true

module Container
  module ServiceMode
    module Orchestrator
      delegate :gitlab_access_token, to: :project

      def call
        case UpdaterConfig.deploy_mode
        when UpdaterConfig::K8S_DEPLOYMENT then run_kubernetes_task
        when UpdaterConfig::COMPOSE_DEPLOYMENT then run_compose_task
        else raise("Unsupported deploy mode: #{UpdaterConfig.deploy_mode}")
        end
      end

      # Use configured internal api url in deployed mode
      #
      # @return [String]
      def internal_api_url
        "#{AppConfig.internal_api_url}/api/internal"
      end

      # Upstream updater environment variables
      #
      # @return [Hash]
      def env_vars
        @env_vars ||= super.reject { |k, _| k.start_with?("STANDALONE_") }
      end

      # Run
      #
      # @return [Update::Run]
      def run
        @run ||= Update::Run.find(run_id)
      end

      # Project configuration
      #
      # @return [Configuration]
      def configuration
        @configuration ||= run.job.project.configuration || raise("Missing project configuration for #{project_name}")
      end

      # Project instance
      #
      # @return [Project]
      def project
        @project ||= run.job.project
      end

      # Run task in kubernetes environment
      #
      # @return [void]
      def run_kubernetes_task
        return Kubernetes::Runner.call(**base_args) unless credential_proxy_enabled?

        Kubernetes::Runner.call(**base_args, proxy_config: proxy_config)
      end
    end
  end
end
