# frozen_string_literal: true

class AddGroupedUpdateFieldsToMergeRequests < ActiveRecord::Migration[8.1]
  def change
    change_table :merge_requests, bulk: true do |t|
      t.string :dependency_group_name
      json_data_column(t, :dependency_changes, default: [], null: false)
      t.index %i[project_id dependency_group_name state], name: "idx_mrs_on_project_group_state"
    end
  end
end
