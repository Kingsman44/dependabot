# frozen_string_literal: true

module Updater
  # Coordinates a logical scheduled update cycle through GoodJob phase batches.
  class UpdateCycleScheduler < ApplicationService
    PHASE_REFRESH = "refresh"
    PHASE_VERSION_UPDATE = "version_update"
    PHASE_SECURITY_UPDATE = "security_backfill"

    # @param [Update::Job] update_job
    # @param [String] phase
    def initialize(update_job:, phase: PHASE_VERSION_UPDATE)
      @update_job = update_job
      @phase = phase
    end

    # @return [GoodJob::Batch]
    def call
      case phase
      when PHASE_REFRESH then enqueue_refresh_phase
      when PHASE_VERSION_UPDATE then enqueue_version_update_phase
      when PHASE_SECURITY_UPDATE then enqueue_security_backfill_phase
      else raise ArgumentError, "Unknown update cycle phase: #{phase}"
      end
    end

    private

    attr_reader :update_job, :phase

    # @return [GoodJob::Batch]
    def enqueue_refresh_phase
      log(:info, "Scheduling targeted existing merge request update runs for update job #{update_job.id}")
      enqueue_phase_batch(
        phase: PHASE_REFRESH,
        next_phase: PHASE_VERSION_UPDATE,
        on_finish: "UpdateCyclePhaseJob"
      ) { ExistingMergeRequestRefreshScheduler.call(update_job: update_job) }
    end

    # @return [GoodJob::Batch]
    def enqueue_version_update_phase
      log(:info, "Scheduling version update runs for update job #{update_job.id}")
      enqueue_phase_batch(
        phase: PHASE_VERSION_UPDATE,
        next_phase: PHASE_SECURITY_UPDATE,
        on_success: "UpdateCyclePhaseJob"
      ) { VersionUpdateScheduler.call(update_job: update_job) }
    end

    # @return [GoodJob::Batch]
    def enqueue_security_backfill_phase
      log(:info, "Scheduling security backfill runs for update job #{update_job.id}")
      enqueue_phase_batch(
        phase: PHASE_SECURITY_UPDATE,
        on_finish: "PostUpdateHooksJob"
      ) { SecurityBackfillScheduler.call(update_job: update_job) }
    end

    # @param [Hash] phase_options
    # @return [GoodJob::Batch]
    def enqueue_phase_batch(**phase_options, &)
      GoodJob::Batch.new.tap do |batch|
        configure_batch(batch, **phase_options)
        batch.add(&)
        batch.enqueue
      end
    end

    # @param [GoodJob::Batch] batch
    # @param [String] phase
    # @param [String, nil] next_phase
    # @param [String, nil] on_finish
    # @param [String, nil] on_success
    # @return [void]
    def configure_batch(batch, phase:, next_phase: nil, on_finish: nil, on_success: nil)
      batch.description = "Dependency update #{phase} phase for update job #{update_job.id}"
      batch.on_finish = on_finish if on_finish
      batch.on_success = on_success if on_success
      batch.properties = batch_properties(phase: phase, next_phase: next_phase)
    end

    # @param [String] phase
    # @param [String, nil] next_phase
    # @return [Hash]
    def batch_properties(phase:, next_phase: nil)
      {
        update_job_id: update_job.id,
        phase: phase,
        next_phase: next_phase
      }.compact
    end
  end
end
