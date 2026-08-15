# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class ObsoleteCloser < ApplicationService
      CURRENT_COMMENT = "This merge request has been closed because the current dependency versions already meet " \
                        "or exceed its proposed updates."
      REMOVED_COMMENT = "This merge request has been closed because this dependency is no longer present in the " \
                        "configured dependency files."
      REMOVED_GROUP_COMMENT = "This merge request has been closed because its dependencies are no longer present " \
                              "in the configured dependency files."
      MIXED_COMMENT = "This merge request has been closed because its proposed dependency updates are already " \
                      "satisfied or no longer apply to the configured dependency files."
      COMMENTS = { current: CURRENT_COMMENT, mixed: MIXED_COMMENT }.freeze

      # @param merge_request [MergeRequest]
      # @param reason [Symbol]
      def initialize(merge_request:, reason:)
        @merge_request = merge_request
        @reason = reason
      end

      # @return [void]
      def call
        log(:info, "Closing obsolete merge request #{merge_request.web_url}")
        Gitlab::BranchRemover.call(project.name, merge_request.source_branch)
        Gitlab::MergeRequest::Commenter.call(project.name, merge_request.iid, audit_comment)
        merge_request.close
      rescue Gitlab::Error::Error, ActiveRecord::ActiveRecordError => e
        log_error(e, message_prefix: "Failed to close obsolete merge request #{merge_request.web_url}")
      end

      private

      attr_reader :merge_request, :reason

      delegate :project, to: :merge_request

      # @return [String]
      def audit_comment
        return removed_comment if reason == :removed

        COMMENTS.fetch(reason)
      end

      # @return [String]
      def removed_comment
        return REMOVED_GROUP_COMMENT if merge_request.dependency_group_name.present?

        REMOVED_COMMENT
      end
    end
  end
end
