# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class SupersededCloser < ApplicationService
      include StandaloneModeConcern

      def initialize(project:, config_entry:, change:, job:, new_merge_request:)
        @project = project
        @config_entry = config_entry
        @change = change
        @job = job
        @new_merge_request = new_merge_request
      end

      # Close merge requests superseded by the newly created merge request
      #
      # @return [void]
      def call
        superseded_merge_requests.each { |merge_request| close_merge_request(merge_request) }
      end

      private

      attr_reader :project, :config_entry, :change, :job, :new_merge_request

      # Superseded open merge requests persisted for the same dependency or group
      #
      # @return [Array<MergeRequest>]
      def superseded_merge_requests
        filter = if change.dependency_group_name
                   { dependency_group_name: change.dependency_group_name }
                 else
                   {
                     update_from: change.previous_versions,
                     main_dependency: change.main_dependency,
                     changed_directories: change.changed_directories
                   }
                 end

        job.superseded_mrs(mr_iid: new_merge_request.iid, **filter)
      end

      # Superseded merge request audit comment
      #
      # @return [String]
      def superseded_comment
        "This merge request has been superseded by #{new_merge_request.web_url}"
      end

      # Close a superseded merge request and leave an audit comment
      #
      # @param merge_request [MergeRequest]
      # @return [void]
      def close_merge_request(merge_request)
        log(:info, "Closing superseded merge request #{merge_request.web_url}")
        Gitlab::BranchRemover.call(project.name, merge_request.source_branch)
        Gitlab::MergeRequest::Commenter.call(project.name, merge_request.iid, superseded_comment)
        persist_close(merge_request)
      rescue Gitlab::Error::Error, ActiveRecord::ActiveRecordError => e
        log_error(e, message_prefix: "Failed to close merge request #{merge_request.web_url}")
      end

      # Persist closed status for tracked merge requests
      #
      # @param merge_request [MergeRequest]
      # @return [void]
      def persist_close(merge_request)
        merge_request.close
      end
    end
  end
end
