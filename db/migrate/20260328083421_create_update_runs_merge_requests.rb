# frozen_string_literal: true

class CreateUpdateRunsMergeRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :update_runs_merge_requests, id: false do |t|
      t.references :update_run, null: false, foreign_key: true
      t.references :merge_request, null: false, foreign_key: true
    end

    add_index :update_runs_merge_requests,
              %i[update_run_id merge_request_id],
              unique: true,
              name: "index_runs_mrs_on_run_id_and_mr_id"
  end
end
