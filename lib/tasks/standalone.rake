# frozen_string_literal: true

return unless AppConfig.standalone?

namespace :standalone do
  desc "Prepare ephemeral standalone execution environment"
  task prepare: :environment do
    ApplicationHelper.log(:info, "Setting up sqlite database")
    Sqlite::Database.reset!

    if StandaloneConfig.default_config && DependabotConfig.config_local_filename
      ApplicationHelper.log(:info, "Saving default config file")
      conf = Base64.strict_decode64(StandaloneConfig.default_config)
      File.write(DependabotConfig.config_local_filename, conf)
    end

    ApplicationHelper.log(:info, "Creating update job instance")
    update_job = Standalone::Setup::JobCreator.call(
      project_name: StandaloneConfig.project_name,
      package_ecosystem: StandaloneConfig.package_ecosystem,
      directory: StandaloneConfig.directory,
      config_name: StandaloneConfig.configuration_entry_name
    )

    if UpdaterConfig.credential_proxy_enabled?
      ApplicationHelper.log(:info, "Writing proxy config")
      Standalone::ProxyConfigWriter.call(update_job)
    end

    if StandaloneConfig.ssl_cert
      ApplicationHelper.log(:info, "Writing custom SSL cert")
      File.write(ENV.fetch(CertWrapper::SSL_CERT_FILE_VAR_NAME), Base64.strict_decode64(StandaloneConfig.ssl_cert))
    end

    ApplicationHelper.log(:info, "Setting up local vulnerability database")
    Standalone::VulnerabilityFetcher.call(update_job)
  rescue StandardError => e
    ApplicationHelper.log_error(e)
    exit(1)
  end

  desc "Create standalone update run"
  task create_run: :environment do
    ApplicationHelper.log(:info, "Creating standalone update run")
    Standalone::Setup::RunCreator.call(
      project_name: StandaloneConfig.project_name,
      security_updates_only: StandaloneConfig.security_updates_only
    )
  rescue Dependabot::Job::SkipJobError => e
    ApplicationHelper.log(:info, e.message)
    exit(5)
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
