# frozen_string_literal: true

# Enqueues targeted refresh runs for grouped merge requests captured before a normal update run.
class GroupedRefreshSchedulerJob < ApplicationJob
  queue_as :default

  # @param [Integer] update_job_id
  # @param [Array<Hash>] refreshes
  # @return [void]
  def perform(update_job_id, refreshes: [])
    Updater::GroupedRefreshScheduler.call(update_job: Update::Job.find(update_job_id), refreshes: refreshes)
  end
end
