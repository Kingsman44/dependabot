# frozen_string_literal: true

module Job
  module Triggers
    # Dependency update trigger class called in updater container
    #
    class DependencyUpdate < ApplicationService
      class Failure < StandardError; end

      include ServiceModeConcern
      prepend CertWrapper

      def initialize(project_name, package_ecosystem, directory, config_name)
        @project_name = project_name
        @package_ecosystem = package_ecosystem
        @directory = directory
        @config_name = config_name
      end

      def call
        if directory.present? && config_name.present?
          log(:warn, "Both directory and config entry name provided, using config entry name for directory lookup")
        end

        validate_config_entries!

        if config_name.present?
          log(:info, "Running updates for multiple config entries") if config_entries.size > 1
          config_entries.each { |config| run_update(config) }
        else
          # if config name is not provided, run dependency for first match by ecosystem and directory
          run_update(config_entries.first)
        end

        validate_errors!
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory, :config_name

      # Execute dependency updates for single directory
      #
      # @param [Hash] config_entry
      # @param [Integer, nil] run_id
      # @return [void]
      def run_update(config_entry, run_id = nil)
        context = job_details(
          job: "dep-update",
          project: project_name,
          ecosystem: package_ecosystem,
          directory: config_entry[:directory]
        )

        run_within_context(context, dependency_updates: true) do
          Dependabot::Update::Runner.call(
            project_name: project_name,
            config_entry: config_entry,
            run_id: run_id
          )
        end
      end

      # Get directories based on named configuration entry
      #
      # @return [Array<String>]
      def config_entries
        @config_entries ||= Dependabot::Config::Fetcher.call(project_name).entries(
          **{ name: config_name, package_ecosystem: package_ecosystem, directory: directory }.compact
        )
      end

      # Validate at least one config entry is present
      #
      # @return [void]
      def validate_config_entries!
        return if config_entries.any?

        raise(ArgumentError, "No configuration entries found for #{search_description}")
      end

      # Check if update run produced any errors
      #
      # @return [void]
      def validate_errors!
        return if UpdateFailures.update_failures.flatten.empty?

        with_ignored_sentry_error { raise(Failure, "Update run contained errors, marking as failed!") }
      end

      # Human-readable description of the search criteria
      #
      # @return [String]
      def search_description
        parts = ["package-ecosystem: #{package_ecosystem}"]
        parts << "directory: #{directory}" if directory.present?
        parts << "config name: #{config_name}" if config_name.present?
        parts.join(", ")
      end
    end
  end
end
