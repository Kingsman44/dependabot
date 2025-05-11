# frozen_string_literal: true

module Job
  module Triggers
    class NotifyRelease < ApplicationService
      using Rainbow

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

        configurations.each do |config|
          context = {
            job: "notify-release",
            project: config[:project_name],
            ecosystem: package_ecosystem,
            dependency: dependency_name
          }

          run_within_context(context) do
            Dependabot::Update::Runner.call(
              dependency_name: dependency_name,
              package_ecosystem: package_ecosystem,
              directory: config[:directory],
              project_name: config[:project_name],
              force_recreate: force_recreate,
              ignore_rules: ignore_rules
            )
          rescue StandardError => e
            log_error(e)
            errors << e
          end

          raise("One or more errors occurred while updating #{dependency_name} for #{package_ecosystem}") if errors.any?
        end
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
        (project_name ? ::Project.where(name: project_name) : ::Project.all).map do |project|
          args = { package_ecosystem: package_ecosystem }
          args[:directory] = directory if directory.present?
          configs = project.configuration&.entries(**args)
          next if configs.blank?

          configs.map { |conf| { project_name: project.name, directory: conf[:directory] } }
        end.flatten.compact
      end
    end
  end
end
