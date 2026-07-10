# frozen_string_literal: true

class AddActionToUpdateRunsMergeRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :update_runs_merge_requests, :action, :string, null: false, default: "unknown"
  end
end
