# frozen_string_literal: true

module Job
  module Triggers
    # Dependency update trigger class called in updater container
    #
    class DependencyUpdate < ApplicationService
      class Failure < StandardError; end

      include ServiceModeConcern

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

        if config_name.present?
          raise(ArgumentError, "No configuration entries found for name: #{config_name}") if directories.empty?

          log(:info, "Running updates for multiple directories: #{directories}") if directories.size > 1
          directories.each { |dir| run_update(dir) }
        else
          run_update(directory)
        end

        validate_errors!
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory, :config_name

      # Execute dependency updates for single directory
      #
      # @param [String] directory
      # @return [void]
      def run_update(directory)
        context = job_details(
          job: "dep-update",
          project: project_name,
          ecosystem: package_ecosystem,
          directory: directory
        )

        run_within_context(context, dependency_updates: true) do
          Dependabot::Update::Runner.call(
            project_name: project_name,
            package_ecosystem: package_ecosystem,
            directory: directory,
            run_id: run_id
          )
        end
      end

      # Get directories based on named configuration entry
      #
      # @return [Array<String>]
      def directories
        @directories ||= Dependabot::Config::Fetcher.call(project_name)
                                                    .entries(name: config_name, package_ecosystem: package_ecosystem)
                                                    .map { |entry| entry[:directory] }
      end

      # Generate random id of dependabot job id variable
      #
      # @return [String]
      def run_id
        SecureRandom.uuid
      end

      # Check if update run produced any errors
      #
      # @return [void]
      def validate_errors!
        failures = UpdateFailures.update_failures

        raise(Failure, "Update run contained errors, marking as failed!") if failures.flatten.any?
      end
    end
  end
end
