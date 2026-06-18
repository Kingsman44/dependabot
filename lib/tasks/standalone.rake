# frozen_string_literal: true

namespace :standalone do
  desc "Prepare ephemeral standalone database"
  task prepare: :environment do
    Standalone::Database.reset!
    Standalone::RunPreparer.call(
      id: ENV.fetch("DEPENDABOT_JOB_ID"),
      project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
      package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
      directory: ENV["STANDALONE_DIRECTORY"],
      config_name: ENV["STANDALONE_CONFIG_NAME"]
    )
  end

  desc "Clean up ephemeral standalone database"
  task cleanup: :environment do
    Standalone::Database.cleanup!
  end

  namespace :proxy do
    desc "Write standalone proxy config artifacts"
    task write_config: :environment do
      Standalone::ProxyConfigWriter.call
    end
  end

  namespace :schema do
    desc "Generate SQLite standalone schema from Rails migrations"
    task dump: :environment do
      abort("standalone:schema:dump requires SETTINGS__STANDALONE=true") unless AppConfig.standalone?

      database_files = [
        "/tmp/dependabot-standalone.sqlite3",
        "/tmp/dependabot-standalone.sqlite3-wal",
        "/tmp/dependabot-standalone.sqlite3-shm"
      ]
      ActiveRecord::Base.connection_pool.disconnect!
      FileUtils.rm_f(database_files)
      ActiveRecord::Base.establish_connection
      ActiveRecord::MigrationContext.new("db/migrate", ActiveRecord::Base.connection_pool.schema_migration).migrate
      Rails.root.join("db/standalone_schema.rb").open("w") do |file|
        file.puts("# This file is generated from db/migrate for standalone SQLite mode. Do not edit manually.")
        ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, file)
      end
    ensure
      ActiveRecord::Base.connection_pool.disconnect!
      FileUtils.rm_f(database_files) if database_files
    end
  end
end
