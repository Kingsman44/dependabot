# frozen_string_literal: true

class UpdateRunnerJob < ApplicationJob
  self.good_job_labels = ["dependency_update"]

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
  # @param [Array<String>, nil] dependency_names
  # @param [String, nil] dependency_group_to_refresh
  # @param [Boolean] security_updates_only
  # @param [Boolean] ignore_rules
  # @return [void]
  def perform(
    job_id,
    dependency_names: nil,
    dependency_group_to_refresh: nil,
    security_updates_only: false,
    ignore_rules: false
  )
    @update_job_id = job_id
    @dependency_names = Array(dependency_names)
    @dependency_group_to_refresh = dependency_group_to_refresh
    @security_updates_only = security_updates_only
    @ignore_rules = ignore_rules

    run_within_context(job_context, dependency_updates: true) do
      run_update
    rescue StandardError => e
      handle_failure(e)
    ensure
      save_worker_logs
    end
  end

  private

  attr_reader :update_job_id,
              :dependency_names,
              :dependency_group_to_refresh,
              :security_updates_only,
              :ignore_rules,
              :update_run

  # Trigger update run via container runner
  #
  # @return [void]
  def run_update
    grouped_refreshes
    create_run!
    Updater::JobTokenIssuer.call(run_store: run_store, run: update_run)
    run_via_container_runner
    enqueue_grouped_refresh_scheduler
  end

  # Create upstream callback-backed update run
  #
  # @return [Update::Run]
  def create_run!
    @update_run = run_store.create_run!(
      update_job: update_job,
      dependency_names: dependency_names,
      dependency_group_to_refresh: dependency_group_to_refresh,
      ignore_rules: ignore_rules,
      security_updates_only: security_updates_only
    )
  end

  # Run updater command via selected container backend
  #
  # @return [void]
  def run_via_container_runner
    Container::Orchestrator.call(
      run: update_run,
      project: update_job.project,
      package_ecosystem: update_job.package_ecosystem,
      directory: update_job.directory,
      config_name: update_job.name,
      command: "update_files"
    )
  end

  # Enqueue grouped refresh scheduler after successful normal update
  #
  # @return [void]
  def enqueue_grouped_refresh_scheduler
    return if dependency_group_to_refresh || grouped_refreshes.empty?

    GroupedRefreshSchedulerJob.perform_later(update_job.id, refreshes: grouped_refreshes)
  end

  # Existing grouped merge requests captured before normal update side effects
  #
  # @return [Array<Hash>]
  def grouped_refreshes
    @grouped_refreshes ||= dependency_group_to_refresh ? [] : Updater::GroupedRefreshScheduler.refreshes_for(update_job)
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

  # Run store backend
  #
  # @return [Updater::RunStore]
  def run_store
    @run_store ||= Updater::RunStore.current
  end

  # Handle update failure
  #
  # @param [StandardError] error
  # @return [void]
  def handle_failure(error)
    return with_ignored_sentry_error { raise(error) } unless update_run && update_run.finished_at.nil?

    run_store.fail_run!(update_run, error: error)
    with_ignored_sentry_error { raise(Container::Failure, "Update job failed") }
  end

  # Save log entries created by worker service
  #
  # @return [void]
  def save_worker_logs
    return unless update_run&.persisted?

    ignored_log_entries = ["Fetching updater container log", "waiting..."]
    logs = UpdateLogs.fetch.reject { |log| ignored_log_entries.any? { |entry| log[:message].include?(entry) } }
    update_run.save_log_entries!(logs)
  end
end
