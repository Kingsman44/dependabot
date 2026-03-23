# frozen_string_literal: true

class RunsController < ApplicationController
  def show
    @run = Update::Run.find(params.require(:id))
    @project = @run.job.project

    respond_to do |format|
      format.html
      format.json { render json: serialize_run(@run, @project) }
    end
  end

  def logs
    log_entries = Update::LogEntry.where(update_run_id: params.required(:id), level: min_log_level)
                                  .order(timestamp: :asc)
                                  .map do |e|
                                    {
                                      timestamp: e.timestamp.strftime("%Y-%m-%d %H:%M:%S %Z"),
                                      level: LogLevel.to_s(e.level),
                                      message: e.message
                                    }
                                  end

    render json: log_entries
  end

  private

  # Minimum log level for the current request
  #
  # Admins may pass `level=0` to include DEBUG entries;
  # everyone else is clamped to INFO (1) and above.
  #
  # @return [Range]
  def min_log_level
    level = (params[:level] || 1).to_i
    level = 1 if level < 1 && !admin?

    level..
  end

  # Serialize a run
  #
  # @param [Update::Run] run
  # @param [Project] project
  # @return [Hash]
  def serialize_run(run, project)
    {
      run_id: run.id,
      project_id: project.id,
      project_name: project.name
    }
  end
end
