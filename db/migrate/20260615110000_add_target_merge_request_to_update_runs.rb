# frozen_string_literal: true

class AddTargetMergeRequestToUpdateRuns < ActiveRecord::Migration[8.1]
  def change
    add_reference :update_runs, :target_merge_request, foreign_key: { to_table: :merge_requests }
  end
end
