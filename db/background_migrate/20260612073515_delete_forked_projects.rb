# frozen_string_literal: true

class DeleteForkedProjects < ActiveRecord::Migration[8.1]
  def up
    deleted_count = 0

    say_with_time("Deleting forked projects and related dependency update data") do
      next unless column_exists?(:projects, :forked_from_id)

      forked_projects.find_each(batch_size: 100) do |project|
        project.destroy!
        deleted_count += 1
      end
    end

    say("Deleted #{deleted_count} forked project(s)")
  end

  def down; end

  private

  def forked_projects
    Project
      .where.not(forked_from_id: nil)
      .or(Project.where.not(forked_from_name: [nil, ""]))
  end
end
