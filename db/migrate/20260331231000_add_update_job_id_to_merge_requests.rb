# frozen_string_literal: true

class AddUpdateJobIdToMergeRequests < ActiveRecord::Migration[8.1]
  def change
    add_reference :merge_requests, :update_job, null: true, foreign_key: true
  end
end
