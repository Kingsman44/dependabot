# frozen_string_literal: true

module Updater
  module Callbacks
    class MarkAsProcessed < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        return if run.finished_at.present?

        run.finalize!(base_commit_sha: payload.fetch("base_commit_sha"), status: final_status)
        PostUpdateHooksJob.perform_later(run.id) if AppConfig.service_mode? && defined?(PostUpdateHooksJob)
      end

      private

      attr_reader :run, :payload

      def final_status
        run.failures.any? ? Update::Run::FAILED : Update::Run::SUCCESS
      end
    end
  end
end
