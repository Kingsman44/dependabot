# frozen_string_literal: true

module Job
  module Triggers
    # Single dependency update on demand run
    #
    class SingleDependencyUpdate < ApplicationService
      using Rainbow

      include ServiceModeConcern
      prepend CertWrapper

      def initialize(
        dependency_name:,
        package_ecosystem:,
        project_name:,
        directory: nil,
        force_recreate: false,
        ignore_rules: false
      )
        @dependency_name = dependency_name
        @package_ecosystem = package_ecosystem
        @project_name = project_name
        @directory = directory
        @force_recreate = force_recreate
        @ignore_rules = ignore_rules
      end

      def call
        errors = []

        run_within_context({ job: "single-dependency-update", project: project_name }.compact) do
          raise("No configurations found for requested dependency update") if configurations.empty?

          configurations.each do |config|
            execution_context.merge!({
              project: config[:project_name],
              ecosystem: package_ecosystem,
              dependency: dependency_name
            })

            Dependabot::Update::Runner.call(
              dependency_name: dependency_name,
              project_name: config[:project_name],
              config_entry: config[:config_entry],
              force_recreate: force_recreate,
              ignore_rules: ignore_rules
            )
          rescue StandardError => e
            log_error(e)
            errors << e
          end
        end
        return unless errors.any?

        raise("One or more errors occurred while updating #{dependency_name} for #{package_ecosystem}")
      end

      private

      attr_reader :dependency_name,
                  :package_ecosystem,
                  :project_name,
                  :ignore_rules,
                  :directory,
                  :force_recreate

      # Configurations for ecosystem
      #
      # @return [Array]
      def configurations
        return @configurations if @configurations

        config = Dependabot::Config::Fetcher.call(project_name)
        args = { package_ecosystem: package_ecosystem, directory: directory }.compact

        log(:info, "Finding configurations for #{args} in project '#{project_name}'")
        @configurations = config.entries(**args).map { |entry| { project_name: project_name, config_entry: entry } }
      end
    end
  end
end
