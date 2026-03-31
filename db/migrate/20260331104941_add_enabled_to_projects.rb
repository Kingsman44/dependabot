# frozen_string_literal: true

class AddEnabledToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :enabled, :boolean, default: true, null: false
  end
end
