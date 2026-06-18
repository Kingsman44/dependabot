# frozen_string_literal: true

class AddDependenciesToUpdateJobs < ActiveRecord::Migration[8.1]
  def change
    add_column :update_jobs, :dependencies, sqlite_database? ? :json : :jsonb, default: [], null: false
  end
end
