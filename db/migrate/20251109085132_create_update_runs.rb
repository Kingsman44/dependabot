# frozen_string_literal: true

class CreateUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :update_runs do |t|
      t.references :update_job, null: false, foreign_key: true
      t.datetime :finished_at
      t.string :status, null: false

      t.timestamps
    end
  end
end
