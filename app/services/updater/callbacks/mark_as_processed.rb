# frozen_string_literal: true

module Updater
  module Callbacks
    class MarkAsProcessed < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        return if run.finished_at.present?

        run_store.finalize_run!(run, base_commit_sha: payload.fetch("base_commit_sha"), status: final_status)
        PostUpdateHooksJob.perform_later(run.id) if AppConfig.service_mode? && defined?(PostUpdateHooksJob)
      end

      private

      attr_reader :run_store, :run, :payload

      def final_status
        run.failures.any? ? Update::Run::FAILED : Update::Run::SUCCESS
      end
    end
  end
end
