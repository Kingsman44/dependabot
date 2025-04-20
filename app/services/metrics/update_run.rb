# frozen_string_literal: true

module Metrics
  class UpdateRun < ApplicationService
    def call
      Project.each do |project|
        last_update_run_at.set({ project: project.name }, project.last_update_run_at&.to_time.to_i)
      end
    end

    private

    def last_update_run_at
      Yabeda.update_runs.last_update_run_at
    end
  end
end
