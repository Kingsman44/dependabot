# frozen_string_literal: true

module Dependencies
  # Job that triggers dependency update execution
  class UpdateRunnerJob < ApplicationJob
    class UnknownUpdaterFailure < StandardError; end
    class UpdateRunFailure < StandardError; end

    RETRYABLE_EXCEPTIONS = [StandardError, UpdateRunFailure].freeze
    UPDATE_ATTEMPTS = UpdaterConfig.job_retries + 1

    self.good_job_labels = ["dependency_update"]

    queue_as :default

    retry_on(*RETRYABLE_EXCEPTIONS, wait: :polynomially_longer, attempts: UPDATE_ATTEMPTS)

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
    # @param [String, nil] discussion_id
    # @param [Boolean] security_updates_only
    # @param [Boolean] ignore_rules
    # @return [void]
    def perform(
      job_id,
      name: Update::Run::VERSION_UPDATE,
      dependency_names: nil,
      dependency_group_to_refresh: nil,
      target_merge_request_id: nil,
      discussion_id: nil,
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
        ignore_rules:,
        discussion_id:
      )

      run_update
    rescue StandardError => e
      log_error(e)
      update_run&.record_failure!(Update::Failure::UNKNOWN_FAILURE_TYPE, error_details: e)
    ensure
      raise UnknownUpdaterFailure, "Update run not found for job_id: #{job_id}" unless update_run

      finalize_update_run
      log_update_results
      update_project_details
      resolve_discussion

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
                :update_run,
                :discussion_id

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
      @discussion_id = attrs.fetch(:discussion_id)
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

    # Target merge request
    #
    # @return [MergeRequest]
    def target_merge_request
      @target_merge_request ||= update_job.merge_requests.find(target_merge_request_id)
    end

    # Run results tables
    #
    # @return [Hash]
    def result_table
      @result_table ||= Update::ResultTable.call(update_run)
    end

    # Run updater command via selected container backend
    #
    # @return [void]
    def run_via_container_runner
      log(:debug, "Triggering container orchestrator with run_id: #{update_run.id}")
      Container::Orchestrator.call(run: update_run)
    end

    # Finalize update run by updating all run attributes
    #
    # @return [void]
    def finalize_update_run
      updater_finished = update_run.reload.updater_finished
      return update_run.finalize! if updater_finished

      update_run.record_failure!(
        Update::Failure::UNKNOWN_FAILURE_TYPE,
        error_details: UnknownUpdaterFailure.new("Updater did not mark run as finished")
      )
      update_run.finalize!
    end

    # Log update result using custom results table
    #
    # @return [void]
    def log_update_results
      results = if result_table.empty?
                  "Results: #{Update::ResultTable::NO_RESULTS}"
                else
                  "Results:\n#{result_table.values.join("\n\n")}"
                end

      log(:info, results)
    rescue ActiveRecord::ActiveRecordError, ArgumentError, KeyError => e
      # Render failures must not retry a dependency update that already completed.
      log_error(e, message_prefix: "Failed to render update run results")
    end

    # Update project details
    #
    # @return [void]
    def update_project_details
      update_job.project.update!(last_update_run_at: update_run.finished_at)
      update_job.project.update!(last_run_status: update_run.status)
    end

    # Post update run status for discussion that triggered it
    #
    # @return [void]
    def resolve_discussion
      return unless target_merge_request_id && discussion_id

      failed = update_run.failed?
      return if failed && retry_attempts_remaining?

      status = failed ? failed_discussion_status : non_failed_discussion_status
      reply_to_discussion(status)
    rescue StandardError => e
      log_error(e, message_prefix: "Failed to post update run status in discussion #{discussion_id}")
    end

    # Check whether ActiveJob can retry the failed update.
    #
    # @return [Boolean]
    def retry_attempts_remaining?
      # ActiveJob increments this counter after perform, so it only contains prior failures here.
      retry_count = exception_executions&.fetch(RETRYABLE_EXCEPTIONS.to_s, nil)
      return executions < UPDATE_ATTEMPTS unless retry_count

      retry_count < UPDATE_ATTEMPTS - 1
    end

    # Post update status to the triggering discussion.
    #
    # @param [Hash] status
    # @return [void]
    def reply_to_discussion(status)
      Gitlab::MergeRequest::DiscussionReplier.call(
        project_name: update_job.project.name,
        mr_iid: target_merge_request.iid,
        discussion_id: discussion_id,
        **status
      )
    end

    # Build non-failed discussion attributes from the actual run status.
    #
    # @return [Hash]
    def non_failed_discussion_status
      return warning_discussion_status if update_run.warning?

      successful_discussion_status
    end

    # Build failed update discussion attributes.
    #
    # @return [Hash]
    def failed_discussion_status
      result = result_table.fetch(:error, Update::ResultTable::NO_RESULTS)
      { note: discussion_message(":x: Update run failed! :x:", result), resolve_discussion: false }
    end

    # Build warning update discussion attributes.
    #
    # @return [Hash]
    def warning_discussion_status
      prefix = ":warning: Update run finished with warnings! :warning:"
      { note: discussion_message(prefix, non_failed_discussion_result), resolve_discussion: true }
    end

    # Build successful update discussion attributes.
    #
    # @return [Hash]
    def successful_discussion_status
      note = discussion_message("Update run finished successfully!", non_failed_discussion_result)
      { note: note, resolve_discussion: true }
    end

    # Render result sections for a non-failed update.
    #
    # @return [String]
    def non_failed_discussion_result
      results = result_table.values_at(:merge_request, :warning).compact
      return Update::ResultTable::NO_RESULTS if results.empty?

      results.join("\n\n")
    end

    # Format the final discussion message.
    #
    # @param [String] prefix
    # @param [String, Terminal::Table] result
    # @return [String]
    def discussion_message(prefix, result)
      "#{prefix}\n\n```\n#{result}\n```"
    end
  end
end
