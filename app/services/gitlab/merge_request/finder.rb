# frozen_string_literal: true

module Gitlab
  module MergeRequest
    # Finds the open merge request that represents an updater dependency change.
    class Finder < ApplicationService
      def initialize(project:, run:, mr_context:, vulnerability_context:)
        @project = project
        @run = run
        @mr_context = mr_context
        @vulnerability_context = vulnerability_context
      end

      # @return [MergeRequest, nil]
      def call
        return run.target_merge_request if run.target_merge_request&.state == "opened"
        return grouped_merge_request if change.grouped?

        ungrouped_merge_request
      end

      private

      attr_reader :project, :run, :mr_context, :vulnerability_context

      delegate :change, to: :mr_context

      # @return [ActiveRecord::Relation<MergeRequest>]
      def merge_requests
        project.merge_requests.where(update_job_id: run.job.id, state: "opened")
      end

      # @return [MergeRequest, nil]
      def grouped_merge_request
        merge_requests.find_by(dependency_group_name: change.dependency_group_name)
      end

      # @return [MergeRequest, nil]
      def ungrouped_merge_request
        ungrouped_merge_requests.find do |merge_request|
          merge_request.main_dependency == change.main_dependency && directory_matches?(merge_request)
        end
      end

      # @return [ActiveRecord::Relation<MergeRequest>]
      def ungrouped_merge_requests
        merge_requests.where(dependency_group_name: nil)
      end

      # @param merge_request [MergeRequest]
      # @return [Boolean]
      def directory_matches?(merge_request)
        return true if change.directory.blank?

        merge_request_directory(merge_request) == change.directory
      end

      # @param merge_request [MergeRequest]
      # @return [String, nil]
      def merge_request_directory(merge_request)
        merge_request.dependency_file_dir.presence ||
          dependency_change_directory(merge_request) ||
          merge_request.directory
      end

      # @param merge_request [MergeRequest]
      # @return [String, nil]
      def dependency_change_directory(merge_request)
        merge_request.dependency_changes.find { |dependency| dependency["directory"].present? }&.fetch("directory")
      end
    end
  end
end
