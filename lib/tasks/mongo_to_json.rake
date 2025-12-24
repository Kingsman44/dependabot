# frozen_string_literal: true

namespace :migration do
  desc "Export MongoDB data to JSON files (run BEFORE upgrading to v4)"
  task :mongo_to_json, [:output_dir] => :environment do |_task, args|
    require_relative "data_migration/mongo_exporter"

    unless Rails.env.production?
      warn "WARNING: You are running the mongo_to_json task in a non-production environment (#{Rails.env})"
      warn "This may lead to exporting test or development data instead of production data"
      warn "Please set RAILS_ENV=production to ensure you are exporting the correct data"
      abort
    end

    # Verify we're using MongoDB
    unless defined?(Mongoid)
      warn "ERROR: This task must be run on a pre-v4 version with MongoDB configured"
      warn "Current database adapter: #{ActiveRecord::Base.connection.adapter_name}" if defined?(ActiveRecord)
      abort
    end

    puts "Migration will use database '#{Mongoid.default_client.database.name}'"
    puts "To change database name, set MONGODB_DATABASE or MONGODB_URI environment variable"

    output_dir = args[:output_dir] || "tmp/migration_data"

    exporter = MongoToPostgresMigration::MongoExporter.new(output_dir: output_dir)
    exporter.export_all
  end
end
