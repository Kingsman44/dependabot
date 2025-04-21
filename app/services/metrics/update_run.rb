# frozen_string_literal: true

module Metrics
  class UpdateRun < ApplicationService
    def call
      Project.each do |project|
        project_label = { project: project.name }
        last_update_run_at.set({ **project_label, ecosystem: "all" }, project.last_update_run_at&.to_time.to_i)

        project.update_jobs.each do |job|
          label = { **project_label, ecosystem: job.package_ecosystem }

          last_update_run_at.set(label, job.last_executed&.to_time.to_i)
          last_update_run_duration.set(label, job.last_runtime)
        end
      end
    end

    private

    # Last update run at gauge
    #
    # @return [Yabeda::Gauge]
    def last_update_run_at
      Yabeda.update_runs.last_update_run_at
    end

    # Last update run duration gauge
    #
    # @return [Yabeda::Gauge]
    def last_update_run_duration
      Yabeda.update_runs.last_update_run_duration
    end
  end
end
