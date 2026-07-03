# frozen_string_literal: true

return unless AppConfig.standalone?

namespace :standalone do
  desc "Prepare ephemeral standalone database"
  task prepare: :environment do
    include ApplicationHelper

    ApplicationHelper.log(:info, "Setting up sqlite database")
    Sqlite::Database.reset!
    ApplicationHelper.log(:info, "Preparing updater environment")
    Standalone::RunPreparer.call(
      id: ENV.fetch("DEPENDABOT_JOB_ID") || raise("DEPENDABOT_JOB_ID is not set!"),
      project_name: StandaloneConfig.project_name,
      package_ecosystem: StandaloneConfig.package_ecosystem,
      directory: StandaloneConfig.directory,
      config_name: StandaloneConfig.configuration_entry_name,
      dependency_names: StandaloneConfig.dependency_names.presence&.split(",") || []
    )

    if UpdaterConfig.credential_proxy_enabled?
      ApplicationHelper.log(:info, "Writing proxy config")
      Standalone::ProxyConfigWriter.call
    end

    if StandaloneConfig.ssl_cert
      ApplicationHelper.log(:info, "Writing custom SSL cert")
      File.write(ENV.fetch(CertWrapper::SSL_CERT_FILE_VAR_NAME), Base64.strict_decode64(StandaloneConfig.ssl_cert))
    end
  rescue StandardError => e
    ApplicationHelper.log_error(e)
    exit(1)
  end
end

namespace :db do
  namespace :standalone do
    desc "Clean up ephemeral standalone database"
    task cleanup: :environment do
      Sqlite::Database.cleanup!
    end

    namespace :schema do
      desc "Generate SQLite standalone schema from Rails migrations"
      task dump: :environment do
        Sqlite::Database.cleanup!

        ActiveRecord::Base.establish_connection
        ActiveRecord::MigrationContext.new("db/migrate", ActiveRecord::Base.connection_pool.schema_migration).migrate
        Rails.root.join("db/standalone_schema.rb").open("w") do |file|
          file.puts("# This file is generated from db/migrate for standalone SQLite mode. Do not edit manually.")
          ActiveRecord::SchemaDumper.dump(ActiveRecord::Base.connection_pool, file)
        end
      ensure
        Sqlite::Database.cleanup!
      end
    end
  end
end
