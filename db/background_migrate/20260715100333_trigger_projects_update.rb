# frozen_string_literal: true

class TriggerProjectsUpdate < ActiveRecord::Migration[8.1]
  def up
    say_with_time("Scheduling one time sync for each project") do
      # Trigger a one time sync for each project with configuration
      projects = Project.where.associated(:configuration)
      projects.each { |project| State::ProjectConfigurationSyncJob.perform_later(project.id) }
      say("Scheduled #{projects.count} projects for update")
    end
  end

  def down; end
end
