# frozen_string_literal: true

module Update
  module Callbacks
    class UpdatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        Gitlab::MergeRequest::Updater.call(
          mr_context: mr_context,
          run: run,
          merge_request: merge_request,
          force_update: run.updating_pull_request?
        )
      end

      private

      # Current GitLab merge request
      #
      # @return [Gitlab::ObjectifiedHash]
      def merge_request
        target_merge_request = run.target_merge_request.tap do |mr|
          raise(Gitlab::MergeRequest::NotFoundError, "Target merge request for update not set in update run!") unless mr
        end

        gitlab.merge_request(project.name, target_merge_request.iid)
      end

      # Change object
      #
      # @return [Gitlab::MergeRequest::Change]
      def change
        @change ||= Gitlab::MergeRequest::Change.new(payload: payload, run: run)
      end

      # MR context
      #
      # @return [Gitlab::MergeRequest::Context]
      def mr_context
        @mr_context ||= Gitlab::MergeRequest::Context.new(
          project: project,
          config_entry: config_entry,
          change: change
        )
      end
    end
  end
end
