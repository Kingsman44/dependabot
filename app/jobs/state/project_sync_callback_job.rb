# frozen_string_literal: true

module State
  # This job is only triggered when sync for all project configurations have completed
  #
  class ProjectSyncCallbackJob < ApplicationJob
    self.good_job_labels = ["batch_enqueuer"]

    queue_as :low

    discard_on StandardError

    def perform(_batch, _context)
      GoodJob::Batch.enqueue do
        Project.all.each { |project| MergeRequestSyncJob.set(queue: :low).perform_later(project.id) }
      end
    end
  end
end
