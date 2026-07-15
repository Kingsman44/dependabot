# frozen_string_literal: true

class ReplaceDirectoryFieldsWithArrays < ActiveRecord::Migration[8.1]
  class MigrationJob < ActiveRecord::Base
    self.table_name = "update_jobs"
  end

  def up
    add_array_columns
    backfill_update_jobs
    prepare_merge_requests_for_background_migration
    remove_index :merge_requests, column: %i[state package_ecosystem directory iid]
    remove_column :update_jobs, :directory
    add_index :merge_requests, %i[state package_ecosystem iid]
  end

  private

  def add_array_columns
    change_table(:update_jobs) { |table| array_data_column(table, :directories, default: []) }
    change_table(:merge_requests) { |table| array_data_column(table, :changed_directories, default: []) }
  end

  def backfill_update_jobs
    MigrationJob.reset_column_information
    MigrationJob.find_each { |job| job.update!(directories: [job.directory]) }
  end

  def prepare_merge_requests_for_background_migration
    change_column_null :merge_requests, :directory, true
    change_column_null :merge_requests, :dependency_file_dir, true
  end
end
