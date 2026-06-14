# frozen_string_literal: true

module Updater
  module Callbacks
    class CallbackService < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      private

      attr_reader :run, :payload

      delegate :project, to: :update_job

      # Change object
      #
      # @return [Gitlab::MergeRequest::Change]
      def change
        @change ||= Gitlab::MergeRequest::Change.new(payload: payload, run: run)
      end

      # Gitlab client with project local token if configured
      #
      # @return [Gitlab::ClientWithRetry] Gitlab client instance
      def gitlab
        @gitlab ||= Gitlab::ClientWithRetry.client(project.gitlab_access_token || CredentialsConfig.gitlab_access_token)
      end

      # Update job of the run
      #
      # @return [Update::Job]
      def update_job
        run.job
      end

      # Configuration entry
      #
      # @return [Configuration::Entry]
      def config_entry
        project.configuration.entry(
          name: update_job.name,
          package_ecosystem: update_job.package_ecosystem,
          directory: update_job.directory
        )
      end
    end
  end
end
