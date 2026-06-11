# frozen_string_literal: true

class AddUpdaterFinishedToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :update_runs, :updater_finished, :boolean, default: false, null: false
  end
end
