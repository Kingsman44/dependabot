# frozen_string_literal: true

class TriggerProjectsUpdate < ActiveRecord::Migration[8.1]
  def up
    say_with_time("Scheduling one time sync for each project") do
      # Trigger a one time sync for each project with configuration
      Project.where.not(configuration: nil).each do |project|
        State::ProjectConfigurationSyncJob.perform_later(project.id)
      end
    end
  end

  def down; end
end
