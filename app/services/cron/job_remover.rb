# frozen_string_literal: true

module Cron
  class JobRemover < ApplicationService
    def initialize(project_name)
      @project_name = project_name
    end

    # Destroy all project related jobs
    #
    # @return [void]
    def call
      log(:info, "Removing all dependency update jobs for project: #{project_name}")
      # TODO: With Solid Queue, recurring tasks are configured differently
      # For now, just remove the Update::Job records
      project = Project.find_by(name: project_name)
      project&.update_jobs&.destroy_all
    end

    private

    attr_reader :project_name
  end
end
