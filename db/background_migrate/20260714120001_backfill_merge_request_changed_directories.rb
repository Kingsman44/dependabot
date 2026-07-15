# frozen_string_literal: true

class BackfillMergeRequestChangedDirectories < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  BATCH_SIZE = 1000

  class MigrationMergeRequest < ActiveRecord::Base
    self.table_name = "merge_requests"
  end

  def up
    MigrationMergeRequest.reset_column_information

    say_with_time("Backfilling merge request changed directories") do
      pending_merge_requests.find_each(batch_size: BATCH_SIZE) do |merge_request|
        backfill_merge_request(merge_request)
      end
    end
  end

  private

  def pending_merge_requests
    MigrationMergeRequest.where(changed_directories: [])
  end

  def backfill_merge_request(merge_request)
    directory = merge_request.dependency_file_dir.presence || merge_request.directory
    return if directory.blank?

    merge_request.update_columns(changed_directories: [directory]) # rubocop:disable Rails/SkipsModelValidations
  end
end
