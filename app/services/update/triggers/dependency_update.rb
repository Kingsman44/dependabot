# frozen_string_literal: true

module Update
  module Triggers
    # Dependency update trigger class called in updater container
    #
    class DependencyUpdate < ApplicationService
      include ServiceModeConcern

      def initialize(project_name, package_ecosystem, directory)
        @project_name = project_name
        @package_ecosystem = package_ecosystem
        @directory = directory
      end

      def call
        context = job_details(
          job: "dep-update",
          project_name: project_name,
          ecosystem: package_ecosystem,
          directory: directory
        )

        run_within_context(context) do
          Dependabot::UpdateService.call(
            project_name: project_name,
            package_ecosystem: package_ecosystem,
            directory: directory
          )
        end

        UpdateFailures.fetch
      rescue StandardError => e
        capture_error(e)
        raise(e)
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory

      # Update job
      #
      # @return [Update::Job]
      def update_job
        @update_job ||= Project.find_or_initialize_by(name: project_name)
                               .update_jobs
                               .find_or_initialize_by(
                                 package_ecosystem: package_ecosystem,
                                 directory: directory
                               )
      end

      # Dependency update run
      #
      # @return [Update::Run]
      def update_run
        @update_run ||= Update::Run.create!(job: update_job)
      end
      alias_method :create_update_run, :update_run
    end
  end
end
