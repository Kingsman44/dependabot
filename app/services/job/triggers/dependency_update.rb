# frozen_string_literal: true

module Job
  module Triggers
    # Dependency update trigger class called in updater container
    #
    class DependencyUpdate < ApplicationService
      include ServiceModeConcern

      def initialize(project_name, package_ecosystem, directory, run_id = nil, config_name = nil)
        @project_name = project_name
        @package_ecosystem = package_ecosystem
        @directory = directory
        @run_id = run_id
        @config_name = config_name
      end

      def call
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
            run_id: run_id || update_run.id.to_s,
            config_name: config_name
          )
        ensure
          save_execution_details
        end

        UpdateFailures.update_failures
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory, :run_id, :config_name

      # Dependency update run
      #
      # @return [Update::Run]
      def update_run
        @update_run ||= Update::Run.new(job: Update::Job.new(
          package_ecosystem: package_ecosystem,
          directory: directory
        ))
      end

      # Mo-op method executed only in service mode
      #
      # @return [void]
      def save_execution_details; end
    end
  end
end
