# frozen_string_literal: true

class AddIndexOnUpdateRunsJobIdCreatedAt < ActiveRecord::Migration[8.1]
  def change
    add_index :update_runs, %i[update_job_id created_at], order: { created_at: :desc },
                                                          name: "index_update_runs_on_job_id_and_created_at_desc"
  end
end
