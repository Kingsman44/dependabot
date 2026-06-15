# frozen_string_literal: true

module Updater
  module Callbacks
    class CreatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        return create_merge_request unless existing_merge_request
        return create_merge_request(newer_version_update: true) if newer_version_update?

        update_existing_merge_request
      end

      private

      def create_merge_request(newer_version_update: false)
        Gitlab::MergeRequest::CreateFromChange.call(
          project: project,
          config_entry: config_entry,
          change: change,
          run: run,
          newer_version_update: newer_version_update
        )
      end

      def update_existing_merge_request
        Gitlab::MergeRequest::UpdateFromChange.call(
          project: project,
          config_entry: config_entry,
          change: change,
          run: run,
          merge_request: existing_merge_request,
          force_update: true
        )
      end

      def existing_merge_request
        @existing_merge_request ||= Gitlab::MergeRequest::FindForChange.call(project: project, run: run, change: change)
      end

      def newer_version_update?
        existing_merge_request.update_to != change.current_versions
      end
    end
  end
end
