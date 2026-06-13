# frozen_string_literal: true

class UpdateRunnerJob < ApplicationJob
  class UnknownUpdaterFailure < StandardError; end
  class UpdateRunFailure < StandardError; end

  self.good_job_labels = ["dependency_update"]

  queue_as :default

  # Prevent concurrent execution of the same update job
  good_job_control_concurrency_with(
    total_limit: 1,
    key: -> { "update_job:#{arguments.first}" }
  )

  retry_on StandardError, UpdateRunFailure, wait: :polynomially_longer, attempts: UpdaterConfig.job_retries + 1

  # Trigger update runner
  #
  # @param [Integer] job_id
  # @param [String] name
  # @param [Array<String>, nil] dependency_names
  # @param [String, nil] dependency_group_to_refresh
  # @param [Boolean] updating_pull_request
  # @param [Boolean] security_updates_only
  # @param [Boolean] ignore_rules
  # @return [void]
  def perform(
    job_id,
    name: Update::Run::VERSION_UPDATE,
    dependency_names: nil,
    dependency_group_to_refresh: nil,
    updating_pull_request: false,
    security_updates_only: false,
    ignore_rules: false
  )
    assign_run_attrs(
      job_id:, name:, dependency_names:, dependency_group_to_refresh:,
      updating_pull_request:, security_updates_only:, ignore_rules:
    )

    run_within_context(job_context, dependency_updates: true) { run_update }
  rescue StandardError => e
    update_run&.record_failure!(error_type: "orchestration_failure", error_details: e)
  ensure
    raise UnknownUpdaterFailure, "Update run not found for job_id: #{job_id}" unless update_run

    save_worker_logs
    finalize_update_run
    update_project_details

    raise UpdateRunFailure, "Update run failed for job_id: #{job_id}" if update_run.failed?
  end

  private

  attr_reader :update_job_id,
              :name,
              :dependency_names,
              :dependency_group_to_refresh,
              :updating_pull_request,
              :security_updates_only,
              :ignore_rules,
              :update_run

  # Persist run options for later updater setup.
  #
  # @param [Hash] attrs
  # @return [void]
  def assign_run_attrs(**attrs)
    @update_job_id = attrs.fetch(:job_id)
    @name = attrs.fetch(:name)
    @dependency_names = Array(attrs.fetch(:dependency_names))
    @dependency_group_to_refresh = attrs.fetch(:dependency_group_to_refresh)
    @updating_pull_request = attrs.fetch(:updating_pull_request)
    @security_updates_only = attrs.fetch(:security_updates_only)
    @ignore_rules = attrs.fetch(:ignore_rules)
  end

  # Trigger update run via container runner
  #
  # @return [void]
  def run_update
    create_run!
    run_via_container_runner
  end

  # Create upstream callback-backed update run
  #
  # @return [Update::Run]
  def create_run!
    @update_run = update_job.runs.create!(
      name: name,
      status: Update::Run::RUNNING,
      dependency_names: dependency_names,
      dependency_group_to_refresh: dependency_group_to_refresh,
      updating_pull_request: updating_pull_request,
      ignore_rules: ignore_rules,
      security_updates_only: security_updates_only
    )
  end

  # Update job
  #
  # @return [Update::Job]
  def update_job
    @update_job ||= Update::Job.find(update_job_id)
  end

  # Run updater command via selected container backend
  #
  # @return [void]
  def run_via_container_runner
    Container::Orchestrator.call(run: update_run)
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

  # Save log entries created by worker service
  #
  # @return [void]
  def save_worker_logs
    ignored_log_entries = [
      "Fetching updater container log", "waiting...",
      "warning: parser/current",
      "please see https://github.com/whitequark/parser#compatibility-with-ruby-mri"
    ]
    logs = UpdateLogs.fetch
                     .reject { |log| ignored_log_entries.any? { |entry| log[:message].include?(entry) } }
                     .map do |log|
                       level = LogLevel.to_numeric(log[:level])
                       message = log[:message]
                                 .strip
                                 .capitalize
                                 .then { |msg| "[#{log[:app_component]}]: #{msg}" }

                       { message: message, level: level, timestamp: log[:timestamp] }
                     end

    update_run.save_log_entries!(logs)
  end

  def finalize_update_run
    updater_finished = update_run.reload.updater_finished
    return update_run.finalize! if updater_finished

    update_run.record_failure!(
      error_type: "unknown_updater_failures",
      error_details: UnknownUpdaterFailure.new("Updater did not mark run as finished")
    )
    update_run.finalize!
  end

  # Update project details
  #
  # @return [void]
  def update_project_details
    update_job.project.update!(last_update_run_at: update_run.finished_at)
    update_job.project.update!(last_run_status: update_run.status)
  end
end
