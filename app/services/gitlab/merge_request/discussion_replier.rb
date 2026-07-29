# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class DiscussionReplier < ApplicationService
      # Reply to discussion
      #
      # @param [String] project_name
      # @param [Number] mr_iid
      # @param [String] discussion_id
      # @param [String] note
      # @param [Boolean] resolve_discussion
      def initialize(project_name:, mr_iid:, discussion_id:, note:, resolve_discussion: false)
        @project_name = project_name
        @mr_iid = mr_iid
        @discussion_id = discussion_id
        @note = note
        @resolve_discussion = resolve_discussion
      end

      def call
        log(:debug, "Replying to discussion '#{discussion_id}' for project '#{project_name}'")
        gitlab.create_merge_request_discussion_note(project_name, mr_iid, discussion_id, body: note)
        return unless resolve_discussion

        gitlab.resolve_merge_request_discussion(project_name, mr_iid, discussion_id, resolved: true)
      end

      private

      attr_reader :project_name, :mr_iid, :discussion_id, :note, :resolve_discussion
    end
  end
end
