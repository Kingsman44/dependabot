# frozen_string_literal: true

class DeleteForkedProjects < ActiveRecord::Migration[8.1]
  def up
    deleted_count = 0

    say_with_time("Deleting forked projects and related dependency update data") do
      forked_projects.find_each(batch_size: 100) do |project|
        project.destroy!
        deleted_count += 1
      end
    end

    say("Deleted #{deleted_count} forked project(s)")
  rescue PG::UndefinedColumn # rubocop:disable Lint/SuppressedException -- columns won't exist on fresh v7 installs
  end

  def down; end

  private

  def forked_projects
    Project
      .where.not(forked_from_id: nil)
      .or(Project.where.not(forked_from_name: [nil, ""]))
  end
end
