# frozen_string_literal: true

class RemoveUpdatingPullRequestFromUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    remove_column :update_runs, :updating_pull_request, :boolean, default: false, null: false
  end
end
