# frozen_string_literal: true

class ReplaceDirectoryFieldsWithArrays < ActiveRecord::Migration[8.1]
  class MigrationJob < ActiveRecord::Base
    self.table_name = "update_jobs"
  end

  class MigrationMergeRequest < ActiveRecord::Base
    self.table_name = "merge_requests"
  end

  def up
    add_array_columns
    backfill_arrays
    remove_index :merge_requests, column: %i[state package_ecosystem directory iid]
    remove_column :update_jobs, :directory
    remove_column :merge_requests, :directory
    remove_column :merge_requests, :dependency_file_dir
    add_index :merge_requests, %i[state package_ecosystem iid]
  end

  private

  def add_array_columns
    change_table(:update_jobs) { |table| array_data_column(table, :directories, default: []) }
    change_table(:merge_requests) { |table| array_data_column(table, :changed_directories, default: []) }
  end

  def backfill_arrays
    MigrationJob.reset_column_information
    MigrationMergeRequest.reset_column_information
    MigrationJob.find_each { |job| job.update!(directories: [job.directory]) }
    MigrationMergeRequest.find_each { |merge_request| backfill_merge_request(merge_request) }
  end

  def backfill_merge_request(merge_request)
    directory = merge_request.dependency_file_dir.presence || merge_request.directory
    merge_request.update!(changed_directories: [directory])
  end
end
