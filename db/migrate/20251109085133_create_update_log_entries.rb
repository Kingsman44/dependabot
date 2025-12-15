# frozen_string_literal: true

class CreateUpdateLogEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :update_log_entries do |t|
      t.references :update_run, null: false, foreign_key: true
      t.datetime :timestamp, null: false
      t.integer :level, null: false
      t.text :message

      t.timestamps
    end

    add_index :update_log_entries, [:level, :timestamp]
  end
end
