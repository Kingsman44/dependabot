# frozen_string_literal: true

module Metrics
  class UpdateRun < ApplicationService
    def call
      Project.all.each do |project|
        label = { project: project.name, ecosystem: "all" }
        last_run_at, last_run_duration = process_jobs(project.update_jobs, label)

        last_update_run_at.set(label, last_run_at)
        last_update_run_duration.set(label, last_run_duration)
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

    # Add metrics for update jobs
    #
    # @param [Array] update_jobs
    # @param [Hash] label
    # @return [Array]
    def process_jobs(update_jobs, label)
      update_jobs.each_with_object([0, 0]) do |job, runs|
        ecosystem_label = { **label, ecosystem: job.package_ecosystem }

        last_run = job.last_executed&.to_time.to_i
        last_update_run_at.set(ecosystem_label, last_run)
        last_update_run_duration.set(ecosystem_label, job.last_runtime)

        if last_run > runs[0]
          runs[0] = last_run
          runs[1] = job.last_runtime
        end
      end
    end
  end
end
