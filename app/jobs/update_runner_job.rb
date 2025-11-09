# frozen_string_literal: true

class UpdateRunnerJob < ApplicationJob
  self.good_job_labels = ["dependency_update"]

  include RunnerHelperConcern
  include UpdateRunHelper

  queue_as :default

  # Prevent concurrent execution of the same update job
  good_job_control_concurrency_with(
    total_limit: 1,
    key: -> { "update_job:#{arguments.first}" }
  )

  retry_on StandardError, wait: :polynomially_longer, attempts: UpdaterConfig.job_retries + 1

  # Trigger update runner
  #
  # @param [Integer] job_id
  # @return [void]
  def perform(job_id)
    @update_job_id = job_id

    run_within_context(job_context, dependency_updates: true) do
      next run_inline if !Rails.env.production? && UpdaterConfig.deploy_mode == UpdaterConfig::TEST_DEPLOYMENT

      run_via_container_runner
    rescue StandardError => e
      handle_failure(e)
    ensure
      save_worker_logs
    end
  end

  private

  attr_reader :update_job_id

  # Trigger update run directly inline for testing
  #
  # @return [void]
  def run_inline
    Job::Triggers::DependencyUpdate.call(
      update_job.project.name,
      update_job.package_ecosystem,
      update_job.directory,
      update_run.id
    )
  end

  # Trigger update run via container runner
  #
  # @return [void]
  def run_via_container_runner
    run_task_in_container(
      update_job.package_ecosystem,
      "update",
      [update_job.project.name, update_job.package_ecosystem, update_job.directory, "", update_run.id]
    )
  end

  # Job context used for logging and error tagging
  #
  # @return [Hash]
  def job_context
    job_details(
      job: "dep-update",
      project: update_job.project.name,
      ecosystem: update_job.package_ecosystem,
      directory: update_job.directory
    )
  end

  # Update job
  #
  # @return [Update::Job]
  def update_job
    @update_job ||= Update::Job.find(update_job_id)
  end

  # Dependency update run
  #
  # @return [Update::Run]
  def update_run
    @update_run ||= Update::Run.create!(job: update_job, status: Update::Run::RUNNING)
  end

  # Handle update failure
  #
  # @param [StandardError] error
  # @return [void]
  def handle_failure(error)
    return with_ignored_sentry_error { raise(error) } unless update_run.finished_at.nil?

    # If update_run is missing finished_at, update job did not finish properly or container did not even start
    # Save execution details in order for update job to not fail silently
    capture_error(error)
    save_execution_details
    with_ignored_sentry_error { raise(Container::Failure, "Update job failed") }
  end

  # Save execution details of the run
  #
  # @return [void]
  def save_execution_details
    log(:debug, "Saving execution details for update run")
    finished_at = Time.zone.now
    status = Update::Run::FAILED

    update_run_details(
      update_run: update_run,
      finished_at: finished_at,
      status: status,
      errors: UpdateFailures.update_failures,
      logs: []
    )
    update_project_details(
      project: update_job.project,
      finished_at: finished_at,
      status: status
    )
  end

  # Save log entries created by worker service
  #
  # @return [void]
  def save_worker_logs
    ignored_log_entries = ["Fetching updater container log", "waiting..."]
    logs = UpdateLogs.fetch.reject { |log| ignored_log_entries.any? { |entry| log[:message].include?(entry) } }
    update_run.save_log_entries!(logs)
  end
end
