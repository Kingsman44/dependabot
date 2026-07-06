# frozen_string_literal: true

module Dependencies
  # GoodJob batch callback that advances a scheduled update cycle to the next phase. Where phases are:
  # - main update run
  # - security update run (vulnerable packages that are not covered by normal update run rules)
  class UpdatePhaseRunnerJob < ApplicationJob
    self.good_job_labels = ["update_cycle"]

    queue_as :default

    # @param [GoodJob::Batch] batch
    # @param [Hash] context
    # @return [void]
    def perform(batch, context)
      return unless advance_event?(context)

      Update::Schedulers::UpdateCycleScheduler.call(
        update_job: Update::Job.find(batch.properties.fetch(:update_job_id)),
        phase: batch.properties.fetch(:next_phase)
      )
    end

    private

    # @param [Hash] context
    # @return [Boolean]
    def advance_event?(context)
      %i[finish success].include?(context[:event])
    end
  end
end
