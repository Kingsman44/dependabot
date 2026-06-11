# frozen_string_literal: true

unless AppConfig.standalone?
  namespace :background_tasks do
    desc "Run background tasks"
    task(run_post_deploy_tasks: :environment) do
      include ApplicationHelper

      errors = []
      tasks = [
        {
          message: "Schedule background migrations",
          task: -> { BackgroundMigrationJob.perform_later }
        }
      ]

      tasks.each do |task|
        log(:info, "### #{task[:message]} ###")
        task[:task].call
        log(:info, "done!")
      rescue StandardError => e
        log_error(e)
        errors << e
      end

      exit(1) unless errors.empty?
    end

    desc "Update local vulnerability database"
    task(update_vulnerability_db: :environment) do
      VulnerabilityUpdateJob.perform_now
    end

    desc "Check db connection"
    task(:check_db, %i[db_name attempts period] => :environment) do |_task, args|
      require "pg"
      include ApplicationHelper

      config = ActiveRecord::Base.connection_db_config.configuration_hash
      host = config[:host]
      port = config[:port]
      db_name = args[:db_name] || config[:database]
      attempts = (args[:attempts] || 5).to_i
      period = (args[:period] || 5).to_i

      attempts.times do |attempt|
        conn = PG.connect(
          host: host,
          port: port,
          user: config[:username],
          password: config[:password],
          dbname: db_name,
          connect_timeout: 5
        )

        conn.exec("SELECT 1")
        break
      rescue StandardError => e
        log(:warn, "PostgreSQL connection attempt #{attempt + 1} failed at #{host}:#{port}: #{e.message.strip}")
        raise(e) if attempt + 1 == attempts

        sleep(period)
        log(:info, "Retrying after waiting #{period} seconds")
      ensure
        conn&.close
      end

      log(:info, "DB connection functional!")
    rescue PG::ConnectionBad => e
      log(:error, "PostgreSQL connection failed at #{host}:#{port}: #{e.message}")
      exit(1)
    rescue PG::Error => e
      log(:error, "PostgreSQL error: #{e.message}")
      exit(1)
    rescue StandardError => e
      log(:error, "Unexpected error checking PostgreSQL: #{e.message}")
      exit(1)
    end

    desc "Run background migrations"
    task(run_background_migrations: :environment) do
      BackgroundMigrationJob.perform_now
    end
  end

  namespace :dependabot do
    desc "Run automatic project registration"
    task(automatic_registration: :environment) do
      ProjectRegistrationJob.perform_now
    end

    desc "Remove dependency updates for project"
    task(:remove, [:project] => :environment) do |_task, args|
      Dependabot::Projects::Remover.call(args[:project])
    end

    desc "Register multiple projects for dependency updates"
    task(:register, [:projects] => :environment) do |_task, args|
      include ApplicationHelper

      args[:projects].split.each do |project_name|
        log(:info, "Registering project '#{project_name}'")
        Dependabot::Projects::Creator.call(project_name).tap { |project| Cron::JobSync.call(project) }
      end
    end

    desc "Register single project for dependency updates with specific gitlab access token"
    task(:register_project, %i[project_name access_token] => :environment) do |_task, args|
      include ApplicationHelper

      project_name = args[:project_name]
      access_token = args[:access_token]

      log(:info, "Registering project '#{project_name}'")
      project = Dependabot::Projects::Creator.call(project_name, access_token: access_token)
      Cron::JobSync.call(project)
    end

    desc "Create user"
    task(:create_user, %i[username password role] => :environment) do |_task, args|
      include ApplicationHelper

      username, password, role = args.values_at(:username, :password, :role)
      raise("username and password arguments required") unless username && password

      User.create!(username: username, password: password, role: role || "admin")
      log(:info, "Successfully created user '#{username}'")
    rescue ActiveRecord::RecordNotFound => e
      log(:error, e.message)
    rescue ActiveModel::StrictValidationFailed
      User.find_by(username: username).update!({ password: password, role: role }.compact)
      log(:info, "Successfully updated user '#{username}'")
    end

    desc "Delete user"
    task(:delete_user, [:username] => :environment) do |_task, args|
      include ApplicationHelper

      username = args[:username]
      raise("username argument required") unless username

      User.find_by(username: args[:username]).delete
      log(:info, "Successfully delete user '#{username}'")
    rescue ActiveRecord::RecordNotFound
      log(:error, "User with username: #{args[:username]} not found!")
    end
  end
end

namespace :dependabot do
  desc "Set up certificates"
  task(setup_certificates: :environment) do
    include ApplicationHelper

    CertWrapper.call
  rescue StandardError => e
    update_run.record_failure!(error_type: "certificate_setup_failure", error_details: e)
    exit(1)
  end

  desc "Build upstream dependabot job json"
  task(build_job_json: :environment) do
    include ApplicationHelper

    Dependabot::Job::JsonWriter.call
  rescue StandardError => e
    update_run.record_failure!(error_type: "job_json_creation_failure", error_details: e)
    exit(1)
  end

  desc "Validate config file"
  task(:validate, %i[project branch] => :environment) do |_task, args|
    include ApplicationHelper

    log(:info, "Validating config '#{DependabotConfig.config_filename}'")
    Dependabot::Config::Fetcher.call(args[:project], branch: args[:branch] || DependabotConfig.config_branch)

    log(:info, "Configuration is valid")
  rescue ContractSchemaError => e
    log(:error, "Configuration not valid: #{e}")
    exit(1)
  end

  if AppConfig.standalone?
    desc "Run dependency update"
    task(:update, %i[project_name package_ecosystem directory config_name] => :environment) do |_task, args|
      include ApplicationHelper

      required_args = args.values_at(:project_name, :package_ecosystem)
      raise("project_name and package_ecosystem arguments required") unless required_args.all?(&:present?)

      optional_args = args.values_at(:directory, :config_name)
      raise("directory or config_name must be provided") if optional_args.none?(&:present?)

      Container::Orchestrator.call(
        run_id: 1,
        job_token: SecureRandom.urlsafe_base64(48),
        project_name: args[:project_name],
        package_ecosystem: args[:package_ecosystem],
        directory: args[:directory],
        config_name: args[:config_name]
      )
    rescue StandardError => e
      log(:error, "Failed to run dependency update: #{e.message}")
      exit(1)
    end
  end
end
