# frozen_string_literal: true

require "active_record/type"

class JobsController < ApplicationController
  def execute
    check_access!

    UpdateRunnerJob.perform_later(
      project_name: job.project.name,
      package_ecosystem: job.package_ecosystem,
      directory: job.directory
    )

    render_alert("Dependency update job was successfully triggered!")
  rescue StandardError => e
    capture_error(e)
    render_alert("Failed to trigger dependency update job: #{e.message}", "danger")
  end

  # :reek:TooManyStatements
  #
  def toggle
    check_access!

    enabled = ActiveRecord::Type::Boolean.new.cast(params.require(:enabled))

    job.update!(enabled: enabled)
    log(:info, "Set job '#{job.name}' state: enabled=#{enabled}")
    render_alert("Successfully #{enabled ? 'enabled' : 'disabled'} dependency update job!")
    # TODO: With Solid Queue recurring tasks, enable/disable will need to be handled differently
  rescue StandardError => e
    capture_error(e)
    render_alert("Failed to change dependency update state: #{e.message}", "danger")
  end

  private

  def job
    @job ||= Update::Job.find(params.require(:id))
  end

  def render_alert(message, alert_type = "success")
    render partial: "shared/alert", locals: {
      message: message,
      alert_type: alert_type,
      extra_classes: ["mx-5"]
    }
  end
end
