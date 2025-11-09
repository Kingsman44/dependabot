# frozen_string_literal: true

class CreateUpdateJobs < ActiveRecord::Migration[8.1]
  def change
    create_table :update_jobs do |t|
      t.references :project, null: false, foreign_key: true
      t.string :name, null: false, index: { unique: true }
      t.string :package_ecosystem, null: false
      t.string :directory, null: false
      t.string :cron, null: false
      t.boolean :enabled, default: true, null: false
      t.text :dependency_files, array: true, default: []

      t.timestamps
    end
  end
end
