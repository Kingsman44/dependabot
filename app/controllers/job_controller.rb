# frozen_string_literal: true

require "active_record/type"

class JobController < ApplicationController
  before_action :authenticate_user!

  def execute
    project = Project.find(job.project_id)

    UpdateRunnerJob.perform_later(
      project_name: project.name,
      package_ecosystem: job.package_ecosystem,
      directory: job.directory
    )

    redirect_back_or_to projects_path, notice: "Triggered job"
  end

  def toggle
    job_name = job.name
    cron_job = Sidekiq::Cron::Job.find(job_name)
    enabled = ActiveRecord::Type::Boolean.new.cast(params.require(:enabled))

    success = enabled ? cron_job.enable! : cron_job.disable!
    raise("Failed to toggle cron job #{job_name} state to enabled=#{enabled}") unless success

    job.update!(enabled: enabled)
    log(:info, "Set cron job '#{job_name}' state: enabled=#{enabled}")

    head :no_content
  end

  private

  def job
    @job ||= Update::Job.find(params.require(:id))
  end
end
