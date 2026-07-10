# frozen_string_literal: true

module Dependencies
  # Job that triggers dependency update execution
  class UpdateRunnerJob < ApplicationJob
    class UnknownUpdaterFailure < StandardError; end
    class UpdateRunFailure < StandardError; end

    self.good_job_labels = ["dependency_update"]

    queue_as :default

    retry_on StandardError, UpdateRunFailure, wait: :polynomially_longer, attempts: UpdaterConfig.job_retries + 1

    before_perform do |job|
      Current.job_labels.push(job.arguments.first)
    end

    # Trigger update runner
    #
    # @param [Integer] job_id
    # @param [String] name
    # @param [Array<String>, nil] dependency_names
    # @param [String, nil] dependency_group_to_refresh
    # @param [Integer, nil] target_merge_request_id
    # @param [Boolean] security_updates_only
    # @param [Boolean] ignore_rules
    # @return [void]
    def perform(
      job_id,
      name: Update::Run::VERSION_UPDATE,
      dependency_names: nil,
      dependency_group_to_refresh: nil,
      target_merge_request_id: nil,
      security_updates_only: false,
      ignore_rules: false
    )
      assign_run_attrs(
        job_id:,
        name:,
        dependency_names:,
        dependency_group_to_refresh:,
        target_merge_request_id:,
        security_updates_only:,
        ignore_rules:
      )

      run_update
    rescue StandardError => e
      log_error(e)
      update_run&.record_failure!(error_type: "orchestration_failure", error_details: e)
    ensure
      raise UnknownUpdaterFailure, "Update run not found for job_id: #{job_id}" unless update_run

      finalize_update_run
      log_update_results
      update_project_details

      raise UpdateRunFailure, "Update run failed for job_id: #{job_id}" if update_run.failed?
    end

    private

    attr_reader :update_job_id,
                :name,
                :dependency_names,
                :dependency_group_to_refresh,
                :target_merge_request_id,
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
      @target_merge_request_id = attrs.fetch(:target_merge_request_id)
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
        target_merge_request_id: target_merge_request_id,
        ignore_rules: ignore_rules,
        security_updates_only: security_updates_only
      ).tap { |run| Current.update_run = run }
      log(:debug, "Created update run for instance job_id: #{update_job_id}, name: #{name}")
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
      log(:debug, "Triggering container orchestrator with run_id: #{update_run.id}")
      Container::Orchestrator.call(run: update_run)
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

    # Render failures must not retry a dependency update that already completed.
    def log_update_results
      summary = Update::ResultSummary.call(run: update_run)
      log(:info, Update::ResultTable.call(summary: summary))
    rescue ActiveRecord::ActiveRecordError, ArgumentError, KeyError => e
      log_error(e, message_prefix: "Failed to render update run results")
    end

    # Update project details
    #
    # @return [void]
    def update_project_details
      update_job.project.update!(last_update_run_at: update_run.finished_at)
      update_job.project.update!(last_run_status: update_run.status)
    end
  end
end
