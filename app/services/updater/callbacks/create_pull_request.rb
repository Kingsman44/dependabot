# frozen_string_literal: true

module Updater
  module Callbacks
    class CreatePullRequest < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        Gitlab::MergeRequest::CreateFromChange.call(project: project, config_entry: config_entry, change: change,
                                                    run: run)
      end

      private

      attr_reader :run_store, :run, :payload

      def change
        @change ||= Gitlab::MergeRequest::Change.new(payload: payload, run: run)
      end

      def project
        update_job.project
      end

      def config_entry
        project.configuration.entry(
          name: update_job.name,
          package_ecosystem: update_job.package_ecosystem,
          directory: update_job.directory
        )
      end

      def update_job
        run.job
      end
    end
  end
end
