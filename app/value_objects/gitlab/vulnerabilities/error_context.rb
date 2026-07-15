# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    class ErrorContext
      # @param [String] dependency_name
      # @param [Hash] error_details
      # @param [String, nil] directory
      def initialize(dependency_name:, error_details:, directory: nil)
        @dependency_name = dependency_name
        @error_details = error_details
        @directory = directory
      end

      attr_reader :dependency_name, :directory

      def latest_resolvable_version
        error_details[:latest_resolvable_version]
      end

      def lowest_non_vulnerable_version
        error_details[:lowest_non_vulnerable_version]
      end

      def explanation
        unless conflicting_dependencies
          return "latest possible version that can be installed is #{latest_resolvable_version}"
        end

        conflicting_dependencies.pluck(:explanation).join("\n")
      end

      private

      attr_reader :error_details

      def conflicting_dependencies
        error_details[:conflicting_dependencies]
      end
    end
  end
end
