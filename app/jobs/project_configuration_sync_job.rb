# frozen_string_literal: true

class ProjectConfigurationSyncJob < ApplicationJob
  self.good_job_labels = ["project_configuration_sync"]

  queue_as :high

  discard_on StandardError

  def perform(project_id)
    run_within_context({ job: "project-sync" }) do
      project = find_project(id: project_id)
      updated_project = Dependabot::Projects::Creator.call(project.name, access_token: project.gitlab_access_token)
      Cron::JobSync.call(updated_project)
    end
  end
end
