# frozen_string_literal: true

# Dynamic job scheduler that evaluates Update::Job records and schedules them based on cron expressions
class DynamicJobSchedulerJob < ApplicationJob
  queue_as :scheduler

  BATCH_SIZE = 100

  # Run scheduler to evaluate and schedule update jobs
  #
  # @return [void]
  def perform(project_id = nil)
    @project_id = project_id

    scheduled_count = 0

    schedulable_jobs.find_each do |job|
      schedule_job(job)
      scheduled_count += 1
    rescue StandardError => e
      log(:error, "Failed to schedule job '#{job.name}': #{e.message}")
      capture_error(e)
    end

    log(:debug, "Dynamic scheduler evaluated jobs, scheduled: #{scheduled_count}") if scheduled_count.positive?
  end

  private

  attr_reader :project_id

  # Get jobs that should be scheduled
  #
  # @return [ActiveRecord::Relation<Update::Job>]
  def schedulable_jobs
    (project_id ? Update::Job.where(project_id: project_id) : Update::Job)
      .where(enabled: true)
      .where("next_run_at <= ?", Time.zone.now)
      .order(:next_run_at)
      .limit(BATCH_SIZE)
      .lock("FOR UPDATE SKIP LOCKED")
  end

  # Schedule the update job and update tracking fields
  #
  # @param [Update::Job] job
  # @return [void]
  def schedule_job(job)
    UpdateRunnerJob.perform_later(
      project_name: job.project.name,
      package_ecosystem: job.package_ecosystem,
      directory: job.directory
    )

    update_job_schedule(job)

    log(:info, "Scheduled update job: #{job.name}")
  end

  # Update job's scheduling tracking fields
  #
  # @param [Update::Job] job
  # @return [void]
  def update_job_schedule(job)
    job.update!(
      last_scheduled_at: Time.zone.now,
      next_run_at: Cron::NextRunCalculator.call(job.cron)
    )
  end
end
