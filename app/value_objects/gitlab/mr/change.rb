# frozen_string_literal: true

module Gitlab
  module Mr
    class Change
      attr_reader :payload, :run

      # @param payload [Hash]
      # @param run [Update::Run]
      def initialize(payload:, run:)
        @payload = payload
        @run = run
      end

      def dependencies
        payload.fetch("dependencies", [])
      end

      def updated_dependency_files
        payload.fetch("updated-dependency-files", [])
      end

      def base_commit_sha
        payload["base-commit-sha"]
      end

      def commit_message
        payload["commit-message"]
      end

      def pr_title
        payload["pr-title"]
      end

      def pr_body
        payload["pr-body"]
      end

      def dependency_group
        payload["dependency-group"]
      end

      def dependency_group_name
        dependency_group&.fetch("name", nil) || run.dependency_group_to_refresh
      end

      def grouped?
        dependency_group_name.present?
      end

      def dependency_names
        names = dependencies.map { |dependency| dependency.fetch("name") }
        names.presence || Array(payload["dependency-names"])
      end

      def main_dependency
        grouped? ? dependency_group_name : dependency_names.first
      end

      def previous_versions
        versions("previous-version")
      end

      def current_versions
        versions("version")
      end

      def directory
        dependencies.first&.fetch("directory", nil) || updated_dependency_files.first&.fetch("directory", nil)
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
