# frozen_string_literal: true

module Updater
  module Callbacks
    class MarkAsProcessed < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        return if run.updater_finished

        run.base_commit_sha = payload.fetch("base_commit_sha")
        run.updater_finished = true
        # In service mode run is finalized by job that triggered update execution
        if AppConfig.standalone?
          run.finished_at = Time.zone.now
          run.status = final_status
        elsif defined?(PostUpdateHooksJob)
          PostUpdateHooksJob.perform_later(run.id)
        end

        run.save!
      end

      private

      attr_reader :run, :payload

      def final_status
        return Update::Run::FAILED if run.failures.any?
        return Update::Run::WARNING if run.warnings.any?

        Update::Run::SUCCESS
      end
    end
  end
end
