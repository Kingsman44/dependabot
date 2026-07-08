# frozen_string_literal: true

class AddMergeRequestCreationBudgetToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    add_column :update_runs, :merge_request_budget, :integer, default: -1, null: false
    add_index :merge_requests, %i[update_job_id state security_update], name: "idx_mrs_on_job_state_security"
  end
end
