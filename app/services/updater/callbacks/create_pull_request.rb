# frozen_string_literal: true

module Updater
  module Callbacks
    class CreatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        return update_existing_merge_request if existing_merge_request

        create_merge_request
      end

      private

      def create_merge_request
        Gitlab::MergeRequest::CreateFromChange.call(
          project: project,
          config_entry: config_entry,
          change: change,
          run: run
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
    end
  end
end
