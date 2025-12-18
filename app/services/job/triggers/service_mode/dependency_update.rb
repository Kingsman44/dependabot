# frozen_string_literal: true

module Job
  module Triggers
    module ServiceMode
      module DependencyUpdate
        include UpdateRunHelper

        private

        # Project
        #
        # @return [Project]
        def project
          @project ||= Project.find_by!(name: project_name)
        end

        # Dependency update run
        #
        # @return [Update::Run]
        def update_run
          @update_run ||= Update::Run.find_by!(id: run_id)
        end

        # Persist execution details
        #
        # @return [void]
        def save_execution_details
          log(:debug, "Saving execution details for dependency update run")
          finished_at = Time.zone.now
          failures = UpdateFailures.update_failures
          impossible_updates = UpdateFailures.update_impossible_failures
          status = if !failures.empty?
                     Update::Run::FAILED
                   elsif !impossible_updates.empty?
                     Update::Run::WARNING
                   else
                     Update::Run::SUCCESS
                   end

          update_run_details(
            update_run: update_run,
            finished_at: finished_at,
            status: status,
            errors: failures
          )
          update_project_details(
            project: project,
            finished_at: finished_at,
            status: status
          )
        end
      end
    end
  end
end
