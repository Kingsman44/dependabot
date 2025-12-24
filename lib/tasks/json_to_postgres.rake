# frozen_string_literal: true

# rubocop:disable Metrics/BlockLength
namespace :migration do
  desc "Import JSON data into PostgreSQL (run AFTER upgrading to v4)"
  task :json_to_postgres, %i[input_dir clear_data] => :environment do |_task, args|
    require_relative "data_migration/postgres_importer"

    include ApplicationHelper

    input_dir = args[:input_dir] || "tmp/migration_data"
    continue_prompt = lambda {
      print "Continue? (yes/no): "
      response = $stdin.gets.chomp
      unless response.casecmp("yes").zero?
        warn "Aborted."
        abort
      end
    }

    unless Dir.exist?(input_dir)
      warn "ERROR: Input directory not found: #{input_dir}"
      warn "Run the mongo_to_json task first from latest v3 release"
      abort
    end

    unless Rails.env.production?
      warn "WARNING: You are running the migration task in '#{Rails.env}' environment!"
      warn "This task is intended to be run in production environment"
      continue_prompt.call
    end

    # Validate PostgreSQL connection before proceeding
    begin
      ActiveRecord::Base.connection.execute("SELECT 1")
      log(:info, "PostgreSQL connection validated successfully")
    rescue StandardError => e
      warn "ERROR: PostgreSQL database connection failed!"
      warn "Error: #{e.message}"
      warn "Please ensure PostgreSQL is running and database is configured correctly"
      abort
    end

    if args[:clear_data] == "true"
      warn "⚠ WARNING: clear_data argument is set to true, task will delete all existing data!"
      continue_prompt.call
    end

    has_github_token = CredentialsConfig.github_access_token.present?

    if has_github_token
      log(
        :info,
        "GitHub access token present, fetching vulnerability data from GitHub Advisory Database before migration"
      )
      Rake::Task["background_tasks:update_vulnerability_db"].invoke
    else
      warn "No GitHub access token present, skipping vulnerability database update and vulnerability issue import"
    end

    MongoToPostgresMigration::PostgresImporter.new(
      input_dir: input_dir,
      clear_data: args[:clear_data] == "true",
      skip_vulnerability_issues: !has_github_token
    ).import_all
  end
end
# rubocop:enable Metrics/BlockLength
