# frozen_string_literal: true

module Update
  module Schedulers
    # Enqueue the standard full dependency update run for an update job.
    class VersionUpdateScheduler < ApplicationService
      # @param [Update::Job] update_job
      def initialize(update_job:)
        @update_job = update_job
      end

      # @return [void]
      def call
        Dependencies::UpdateRunnerJob.perform_later(update_job.id, name: Update::Run::VERSION_UPDATE)
        log(:info, "Enqueued version update run for update job #{update_job.id}")
      end

      private

      attr_reader :update_job
    end
  end
end
