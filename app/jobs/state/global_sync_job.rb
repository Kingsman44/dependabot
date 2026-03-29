# frozen_string_literal: true

module State
  class GlobalSyncJob < ApplicationJob
    self.good_job_labels = ["batch_enqueuer"]

    queue_as :low

    discard_on StandardError

    def perform
      GoodJob::Batch.enqueue(on_finish: ProjectSyncCallbackJob) do
        Project.all.each { |project| ProjectConfigurationSyncJob.set(queue: :low).perform_later(project.id) }
      end
    end
  end
end
