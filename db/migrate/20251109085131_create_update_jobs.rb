# frozen_string_literal: true

class CreateUpdateJobs < ActiveRecord::Migration[8.1]
  def change
    create_table :update_jobs do |t|
      t.references :project, null: false, foreign_key: true
      t.string :name
      t.string :package_ecosystem, null: false
      t.string :directory, null: false
      t.string :cron, null: false
      t.boolean :enabled, default: true, null: false
      t.text :dependency_files, array: true, default: []
      t.datetime :next_run_at
      t.datetime :last_scheduled_at

      t.timestamps
    end

    add_index :update_jobs, :name, unique: true, where: "name IS NOT NULL"
  end
end
