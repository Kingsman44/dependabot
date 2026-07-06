# frozen_string_literal: true

module Dependencies
  # Dependency update job scheduler that evaluates Update::Job records and schedules them based on cron expressions
  class UpdateJobSchedulerJob < ApplicationJob
    self.good_job_labels = ["cron"]

    queue_as :scheduler

    BATCH_SIZE = 100

    # Run scheduler to evaluate and schedule update jobs
    #
    # @return [void]
    def perform(project_id = nil)
      @project_id = project_id

      scheduled_count = 0

      run_within_context({ job: "update-job-scheduler" }) do
        schedulable_jobs.each do |job|
          schedule_job(job)
          scheduled_count += 1
        rescue StandardError => e
          log_error(e, message_prefix: "Failed to schedule job: '#{job.id}'")
        end

        log(:debug, "Dynamic scheduler evaluated jobs, scheduled: #{scheduled_count}") if scheduled_count.positive?
      end
    end

    private

    attr_reader :project_id

    # Get jobs that should be scheduled
    #
    # @return [ActiveRecord::Relation<Update::Job>]
    def schedulable_jobs
      (project_id ? Update::Job.where(project_id: project_id) : Update::Job)
        .joins(:project).where(project: { enabled: true })
        .where(enabled: true)
        .where(next_run_at: ..Time.zone.now)
        .order(:next_run_at)
        .limit(BATCH_SIZE)
        .lock("FOR UPDATE SKIP LOCKED")
    end

    # Schedule the update job and update tracking fields
    #
    # @param [Update::Job] job
    # @return [void]
    def schedule_job(job)
      Update::Schedulers::UpdateCycleScheduler.call(update_job: job)
      job.update!(last_scheduled_at: Time.zone.now, next_run_at: Cron::NextRunCalculator.call(job.cron))
      log(:debug, "Scheduled update job with id: #{job.id}")
    end
  end
end
