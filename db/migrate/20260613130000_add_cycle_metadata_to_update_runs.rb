# frozen_string_literal: true

class AddCycleMetadataToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    change_table :update_runs, bulk: true do |t|
      t.string :name, default: "version_update", null: false
      t.boolean :updating_pull_request, default: false, null: false
    end
  end
end
