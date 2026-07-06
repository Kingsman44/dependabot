# frozen_string_literal: true

require "active_record/type"

class JobsController < ApplicationController
  include ProjectsSerializer

  before_action :check_access!, except: %i[show runs]

  # Trigger update job
  #
  # @return [void]
  def execute
    Update::Schedulers::UpdateCycleScheduler.call(update_job: job)

    render_alert("Dependency update job was successfully triggered!")
  rescue StandardError => e
    capture_error(e)
    render_alert("Failed to trigger dependency update job: #{e.message}", "danger")
  end

  # Toggle update job enabled/disabled
  #
  # @return [void]
  def toggle
    enabled = ActiveRecord::Type::Boolean.new.cast(params.require(:enabled))

    job.update!(enabled: enabled)
    log(:info, "Set job '#{job.id}' state: enabled=#{enabled}")
    render_alert("Successfully #{enabled ? 'enabled' : 'disabled'} dependency update job!")
  rescue StandardError => e
    capture_error(e)
    render_alert("Failed to change dependency update state: #{e.message}", "danger")
  end

  # Show update job detail
  #
  # @return [void]
  def show
    project = job.project

    render json: serialize_job(job, project).merge(
      project_name: project.name,
      project_id: project.id,
      project_enabled: project.enabled
    )
  end

  # List recent runs for a job
  #
  # @return [void]
  def runs
    runs_scope = job.runs
                    .includes(:merge_requests)
                    .order(created_at: :desc)

    pagy, records = pagy(:keyset, runs_scope, limit: 6)

    render json: {
      runs: records.map { |run| serialize_recent_run(run) },
      pagination: { has_next_page: pagy.next.present?, end_cursor: pagy.next }
    }
  end

  private

  def job
    @job ||= Update::Job.find(params.require(:id))
  end

  def render_alert(message, alert_type = "success")
    render json: { message: message, type: alert_type }
  end

  # Serialize a run for the recent runs list
  #
  # @param [Update::Run] run
  # @return [Hash]
  def serialize_recent_run(run)
    {
      id: run.id,
      name: run.name,
      status: run.status,
      created_at: relative_time(run.created_at),
      runtime: distance_in_time(run.created_at, run.finished_at),
      merge_requests: run.merge_requests.map { |mr| { iid: mr.iid, web_url: mr.web_url } }
    }
  end
end
