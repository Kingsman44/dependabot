# frozen_string_literal: true

class AddSchedulingFieldsToUpdateJobs < ActiveRecord::Migration[8.1]
  def change
    change_table :update_jobs, bulk: true do |t|
      t.datetime :next_run_at
      t.datetime :last_scheduled_at
    end
  end
end
