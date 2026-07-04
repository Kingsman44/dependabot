# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class CloseSuperseded < ApplicationService
      COMMENT_TEMPLATE = "This merge request has been superseded by %<web_url>s"

      def initialize(project:, config_entry:, change:, new_merge_request:)
        @project = project
        @config_entry = config_entry
        @change = change
        @new_merge_request = new_merge_request
      end

      # Close merge requests superseded by the newly created merge request
      #
      # @return [void]
      def call
        superseded_merge_requests.each { |merge_request| close_merge_request(merge_request) }
      end

      private

      attr_reader :project, :config_entry, :change, :new_merge_request

      # Superseded open merge requests persisted for the same dependency or group
      #
      # @return [Array<MergeRequest>]
      def superseded_merge_requests
        extra_args = if change.dependency_group_name
                       { dependency_group_name: change.dependency_group_name }
                     else
                       { update_from: change.previous_versions, main_dependency: change.main_dependency }
                     end

        project.superseded_mrs(
          package_ecosystem: config_entry[:package_ecosystem],
          directory: dependency_file_directory,
          mr_iid: new_merge_request.iid,
          **extra_args
        )
      end

      # Dependency file directory used by persisted merge request records
      #
      # @return [String, nil]
      def dependency_file_directory
        change.directory || config_entry[:directory]
      end

      # Close a superseded merge request and leave an audit comment
      #
      # @param merge_request [MergeRequest]
      # @return [void]
      def close_merge_request(merge_request)
        project_name = project.name

        log(:debug, "Closing superseded merge request #{merge_request.web_url}")
        Gitlab::BranchRemover.call(project_name, merge_request.branch)
        Gitlab::MergeRequest::Commenter.call(
          project_name,
          merge_request.iid, "This merge request has been superseded by #{new_merge_request.web_url}"
        )
        merge_request.close
      rescue Gitlab::Error::Error, ActiveRecord::ActiveRecordError => e
        log_error(e, message_prefix: "Failed to close merge request #{merge_request.web_url}")
      end
    end
  end
end
