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
      array_data_column(t, :dependency_files, default: [])
      t.datetime :next_run_at
      t.datetime :last_scheduled_at

      t.timestamps
    end
  end
end
