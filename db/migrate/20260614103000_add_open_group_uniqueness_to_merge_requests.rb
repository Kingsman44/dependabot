# frozen_string_literal: true

class AddOpenGroupUniquenessToMergeRequests < ActiveRecord::Migration[8.1]
  INDEX_NAME = "idx_mrs_unique_open_group_per_job"

  def change
    add_index :merge_requests,
              %i[update_job_id dependency_group_name],
              unique: true,
              where: "state = 'opened' AND dependency_group_name IS NOT NULL AND update_job_id IS NOT NULL",
              name: INDEX_NAME
  end
end
