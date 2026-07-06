# frozen_string_literal: true

module Update
  module Callbacks
    class CreatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        if existing_merge_request.nil? || newer_version_update?
          log(:info, "Creating merge request for '#{change.dependency_names}'")
          return create_merge_request
        end

        log(:info, "Updating merge request !#{existing_merge_request.iid}")
        update_existing_merge_request
      end

      private

      def existing_merge_request
        @existing_merge_request ||= Gitlab::MergeRequest::FindForChange.call(project: project, run: run, change: change)
      end

      def create_merge_request
        Gitlab::MergeRequest::CreateFromChange.call(
          project: project,
          config_entry: config_entry,
          change: change,
          run: run,
          newer_version_update: newer_version_update?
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

      def newer_version_update?
        return false unless existing_merge_request

        existing_merge_request.update_to != change.current_versions
      end
    end
  end
end
