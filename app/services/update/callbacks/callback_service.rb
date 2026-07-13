# frozen_string_literal: true

module Update
  module Callbacks
    class CallbackService < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      private

      attr_reader :run, :payload

      delegate :project, :config_entry, to: :update_job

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
    end
  end
end
