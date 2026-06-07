# frozen_string_literal: true

unless AppConfig.standalone?
  # rubocop:disable Metrics/BlockLength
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

    desc "Update GitHub GraphQL schema"
    task(update_github_schema: :environment) do
      GraphQL::Client.dump_schema(Github::GraphqlHelper::HTTPAdapter, "config/schemas/github/github_schema.json")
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
    desc "Recreate merge request"
    task(:recreate_mr, %i[project mr_iid discussion_id] => :environment) do |_task, args|
      Mr::RecreateJob.perform_now(args[:project], args[:mr_iid], args[:discussion_id])
    rescue StandardError => e
      log_error(e)

      exit(1)
    end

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

    desc "Update project dependencies"
    task(:update, [:run_id] => :environment) do |_task, args|
      include ApplicationHelper

      run_id = args[:run_id]
      raise(ArgumentError, "run_id must be provided") if run_id.blank?

      UpdateRunnerJob.perform_now(run_id)
    rescue StandardError => e
      log_error(e, with_stacktrace: false)

      exit(1)
    end

    desc "Trigger updates for specific dependency"
    task(
      :update_single_dependency, %i[
        dependency_name
        project_name
        package_ecosystem
        directory
        force_recreate
        ignore_rules
      ] => :environment
    ) do |_task, args|
      include ApplicationHelper

      dependency_name, project_name, package_ecosystem = args.values_at(
        :dependency_name,
        :project_name,
        :package_ecosystem
      )

      if dependency_name.blank? && package_ecosystem.blank?
        raise(ArgumentError, "dependency name and package ecosystem must be provided")
      end

      NotifyReleaseJob.perform_now(
        dependency_name: dependency_name,
        project_name: project_name,
        package_ecosystem: package_ecosystem,
        directory: args[:directory],
        ignore_rules: args[:ignore_rules]
      )
    rescue StandardError => e
      log_error(e)

      exit(1)
    end
  end
end

if AppConfig.standalone?
  namespace :dependabot do
    desc "Update project dependencies"
    task(:update, %i[project_name package_ecosystem directory config_name] => :environment) do |_task, args|
      include ApplicationHelper

      project_name, package_ecosystem, directory, config_name = args.values_at(
        :project_name,
        :package_ecosystem,
        :directory,
        :config_name
      )

      if [project_name, package_ecosystem].any?(&:blank?)
        raise(ArgumentError, "project name and package ecosystem must be provided")
      elsif directory.blank? && config_name.blank?
        raise(ArgumentError, "directory or config entry name must be provided")
      end

      run_store = Updater::RunStore.new
      server = nil
      run = nil

      begin
        require "dependabot/updater/builder_context"

        context = Dependabot::Updater::BuilderContext::StandaloneContext.new(
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          directory: directory,
          config_name: config_name
        )
        run = run_store.create_run!(update_job: context.update_job)
        Updater::JobTokenIssuer.call(run_store: run_store, run: run)
        server = Updater::CallbackServer.start(run_store: run_store)

        Container::Orchestrator.call(
          run: run,
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          directory: directory,
          config_name: config_name,
          command: "update_files"
        )

        exit(1) unless run.success?
      rescue StandardError => e
        run_store.fail_run!(run, error: e) if run&.finished_at.nil?
        log_error(e, with_stacktrace: false)
        exit(1)
      ensure
        server&.stop
      end
    end

    desc "Trigger updates for specific dependency"
    task(
      :update_single_dependency, %i[
        dependency_name
        project_name
        package_ecosystem
        directory
        force_recreate
        ignore_rules
      ] => :environment
    ) do |_task, args|
      include ApplicationHelper

      dependency_name, project_name, package_ecosystem = args.values_at(
        :dependency_name, :project_name, :package_ecosystem
      )

      if [dependency_name, project_name, package_ecosystem].any?(&:blank?)
        raise(ArgumentError, "dependency name, project name and package ecosystem must be provided")
      end

      run_store = Updater::RunStore.new
      server = nil
      run = nil

      begin
        require "dependabot/updater/builder_context"

        context = Dependabot::Updater::BuilderContext::StandaloneContext.new(
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          directory: args[:directory],
          config_name: nil
        )
        run = run_store.create_run!(
          update_job: context.update_job,
          dependency_names: [dependency_name],
          ignore_rules: ActiveModel::Type::Boolean.new.cast(args[:ignore_rules])
        )
        Updater::JobTokenIssuer.call(run_store: run_store, run: run)
        server = Updater::CallbackServer.start(run_store: run_store)

        Container::Orchestrator.call(
          run: run,
          project_name: project_name,
          package_ecosystem: package_ecosystem,
          directory: args[:directory],
          config_name: nil,
          command: "update_files"
        )

        exit(1) unless run.success?
      rescue StandardError => e
        run_store.fail_run!(run, error: e) if run&.finished_at.nil?
        log_error(e)
        exit(1)
      ensure
        server&.stop
      end
    end
  end
end

namespace :dependabot do
  desc "Build upstream dependabot job json"
  task(build_job_json: :environment) do
    require "dependabot/updater/job_json_task"

    Dependabot::Updater::JobJsonTask.call
  end

  desc "Run repository-owned test updater command"
  task(test_update_files: :environment) do
    require "dependabot/updater/test_update_files_task"

    Dependabot::Updater::TestUpdateFilesTask.call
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
end
# rubocop:enable Metrics/BlockLength
