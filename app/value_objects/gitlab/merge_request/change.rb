# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class Change
      attr_reader :payload, :run

      # @param payload [Hash]
      # @param run [Update::Run]
      def initialize(payload:, run:)
        @payload = payload
        @run = run
      end

      def dependency_names
        @dependency_names ||= dependencies
                              .map { |dependency| dependency.fetch("name") }
                              .presence || Array(payload["dependency_names"])
      end

      def dependencies
        payload["dependencies"] || []
      end

      def updated_dependency_files
        payload["updated_dependency_files"] || []
      end

      def base_commit_sha
        payload["base_commit_sha"]
      end

      def commit_message
        payload["commit_message"]
      end

      def pr_title
        payload["pr_title"]
      end

      def pr_body
        payload["pr_body"]
      end

      def dependency_group
        payload["dependency_group"]
      end

      def dependency_group_name
        dependency_group&.fetch("name", nil) || run.dependency_group_to_refresh
      end

      def grouped?
        dependency_group_name.present?
      end

      def main_dependency
        grouped? ? dependency_group_name : dependency_names.first
      end

      def previous_versions
        versions("previous_version")
      end

      def current_versions
        versions("version")
      end

      def changed_directories
        return @changed_directories if defined?(@changed_directories)

        @changed_directories = updated_dependency_files.filter_map { |file| file["directory"].presence }.uniq.freeze
        return @changed_directories if @changed_directories.any?

        raise MissingChangedDirectoriesError, "Updater change did not provide updated-file directories"
      end

      def reason
        payload["reason"]
      end

      private

      def versions(key)
        dependencies.filter_map { |dependency| dependency[key] }.join(", ").presence
      end
    end
  end
end
