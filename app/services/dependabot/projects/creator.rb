# frozen_string_literal: true

module Dependabot
  module Projects
    # Create or update Project
    #
    class Creator < ApplicationService # rubocop:disable Metrics/ClassLength
      def initialize(project_name, access_token: nil, config: nil)
        @access_token = access_token
        @config = config
        @project_name = project_name.tap do |name|
          raise ArgumentError, "Project name must be full path of the project" if name.match?(/^\d+$/)
        end
      end

      # Create or update existing project
      #
      # @return [Project, nil] response info
      def call
        Gitlab::ClientWithRetry.client_access_token = access_token if access_token

        validate_project_exists

        if gitlab_project.archived
          log(:warn, "Project is in archived state and can't be added to dependency updates!")
          return
        end

        handle_webhook
        save_project
      end

      private

      delegate :webhook_id, to: :project, prefix: :internal

      attr_reader :project_name, :access_token

      # Save webhook if dependabot url is configured
      #
      # @return [void]
      def handle_webhook
        return unless AppConfig.dependabot_url && AppConfig.create_project_hook
        return project.webhook_id = create_webhook if project.new_record?
        return delete_webhook if config.blank?

        project.webhook_id = update_or_create_webhook
      rescue Gitlab::Error::Forbidden => e
        log_error(e)
      end

      # Delete webhook from upstream
      #
      # @return [void]
      def delete_webhook
        return unless internal_webhook_id || gitlab_hook_id

        log(:debug, "Deleting webhook for project #{project_name}")
        [gitlab_hook_id, internal_webhook_id].compact.uniq.each do |hook_id|
          Gitlab::Hooks::Remover.call(project_name, webhook_id: hook_id)
        rescue Gitlab::Error::NotFound
          log(:debug, "Webhook for project #{project_name} not found!")
        rescue Gitlab::Error::Forbidden => e
          log_error(e)
        end

        project.webhook_id = nil
      end

      # Update existing webhook
      #
      # @return [void]
      def update_or_create_webhook
        return internal_webhook_id if internal_webhook_id == gitlab_hook_id
        return create_webhook if internal_webhook_id.blank?
        return gitlab_hook_id if gitlab_hook_id.present?

        Gitlab::Hooks::Updater.call(project_name,
                                    default_branch: default_branch,
                                    webhook_id: internal_webhook_id)
      rescue Gitlab::Error::NotFound
        # If webhook was not found, it means it was deleted manually, so we create a new one
        create_webhook
      end

      def create_webhook
        Gitlab::Hooks::Creator.call(project_name, default_branch: default_branch)
      end

      # Save project
      #
      # @return [Project]
      def save_project
        project.id = gitlab_project.id
        project.web_url = gitlab_project.web_url
        update_configuration if config
        project.gitlab_access_token = access_token if access_token
        project.forked_from_id = forked_from[:forked_from_id]
        project.forked_from_name = forked_from[:forked_from_name]
        project.save!

        project
      end

      # Update or create configuration
      #
      # @return [void]
      def update_configuration
        return project.configuration = config unless project.configuration

        project.configuration.assign_attributes(
          updates: config.updates,
          registries: config.registries,
          forked: config.forked
        )
      end

      # Existing project
      #
      # @return [Project]
      def project
        @project ||= Project.find_or_initialize_by(name: project_name)
      end

      # Dependabot configuration
      #
      # @return [Array]
      def config
        @config ||= begin
          branch = DependabotConfig.config_branch || default_branch
          Config::Fetcher.call(project_name, branch: branch)
        rescue MissingConfigurationError
          log(:debug, "Project #{project_name} does not have configuration!")
          nil
        rescue Gitlab::Error::BadRequest
          log_error("Project #{project_name} does not have repository!")
          nil
        end
      end

      # Gitlab project
      #
      # @return [Gitlab::ObjectifiedHash]
      def gitlab_project
        @gitlab_project ||= gitlab.project(project_name)
      end

      # Project default branch
      #
      # @return [String]
      def default_branch
        @default_branch ||= gitlab_project.default_branch
      rescue NoMethodError
        raise "Project '#{project_name}' is missing default branch"
      end

      # Parent project id if exists
      #
      # @return [Hash]
      def forked_from
        return @forked_from if defined?(@forked_from)

        id = gitlab_project.to_h.dig("forked_from_project", "id")
        name = gitlab_project.to_h.dig("forked_from_project", "path_with_namespace")
        @forked_from = { forked_from_id: id, forked_from_name: name }
      end

      # Webhook id from gitlab if exists
      #
      # @return [Integer, nil] Webhook ID if exists, otherwise nil
      def gitlab_hook_id
        return @gitlab_hook_id if defined?(@gitlab_hook_id)

        @gitlab_hook_id = Gitlab::WebhookFinder.find(project_name)
      end

      alias_method :validate_project_exists, :gitlab_project
    end
  end
end
