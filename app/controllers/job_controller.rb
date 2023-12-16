# frozen_string_literal: true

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

    if params[:enabled] == "true"
      success = cron_job.enable!
      raise("Failed to enable cron job #{job_name}") unless success

      job.update!(enabled: true) && log(:debug, "Enabled cron job '#{job_name}'")
    else
      success = cron_job.disable!
      raise("Failed to disable cron job #{job_name}") unless success

      job.update!(enabled: false) && log(:debug, "Disabled cron job '#{job_name}'")
    end

    head :no_content
  end

  private

  def job
    @job ||= Update::Job.find(params.require(:id))
  end
end
