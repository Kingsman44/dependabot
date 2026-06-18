# frozen_string_literal: true

return unless AppConfig.standalone?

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
    Standalone::ProxyConfigWriter.call
  end
end

namespace :db do
  namespace :standalone do
    desc "Clean up ephemeral standalone database"
    task cleanup: :environment do
      Standalone::Database.cleanup!
    end

    namespace :schema do
      desc "Generate SQLite standalone schema from Rails migrations"
      task dump: :environment do
        Standalone::Database.cleanup!

        ActiveRecord::Base.establish_connection
        ActiveRecord::MigrationContext.new("db/migrate", ActiveRecord::Base.connection_pool.schema_migration).migrate
        Rails.root.join("db/standalone_schema.rb").open("w") do |file|
          file.puts("# This file is generated from db/migrate for standalone SQLite mode. Do not edit manually.")
          ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, file)
        end
      ensure
        Standalone::Database.cleanup!
      end
    end
  end
end
