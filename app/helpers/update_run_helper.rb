# frozen_string_literal: true

# Helper methods for finalizing update run details
#
module UpdateRunHelper
  # Project
  #
  # @return [Project]
  def project
    @project ||= Project.find_by(name: project_name)
  end

  # Update run details
  #
  # @params [Update::Run] update_run
  # @param [Time] finished_at
  # @param [String] status
  # @param [Array] errors
  # @return [void]
  def update_run_details(update_run:, finished_at:, status:, errors:, logs: UpdateLogs.fetch)
    update_run.update_attributes!(finished_at: finished_at, status: status)
    update_run.save_errors!(errors)
    update_run.save_log_entries!(logs)
  end

  # Update project last update run details
  #
  # @param [Time] finished_at
  # @param [String] status
  # @return [void]
  def update_project_details(finished_at:, status:)
    project.update_attributes!(last_update_run_at: finished_at)
    project.update_attributes!(last_run_status: status)
  end
end
