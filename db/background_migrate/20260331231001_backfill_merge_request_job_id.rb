# frozen_string_literal: true

class BackfillMergeRequestJobId < ActiveRecord::Migration[8.1]
  def up
    MergeRequest.where(update_job_id: nil).find_each(batch_size: 1000) do |mr|
      run = mr.update_runs.order(created_at: :desc).first
      next unless run

      mr.update_columns(update_job_id: run.update_job_id) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def down
    MergeRequest.where.not(update_job_id: nil).update_all(update_job_id: nil) # rubocop:disable Rails/SkipsModelValidations
  end
end
