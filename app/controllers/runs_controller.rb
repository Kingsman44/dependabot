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

  private

  # Serialize a run with its log entries for the run detail page
  #
  # @param [Update::Run] run
  # @param [Project] project
  # @return [Hash]
  def serialize_run(run, project)
    {
      run_id: run.id,
      project_id: project.id,
      project_name: project.name,
      log_entries: run.log_entries.where(level: 1..).order(timestamp: :asc).map do |e|
        {
          timestamp: e.timestamp.strftime("%Y-%m-%d %H:%M:%S %Z"),
          level: LogLevel.to_s(e.level),
          message: e.message
        }
      end
    }
  end
end
