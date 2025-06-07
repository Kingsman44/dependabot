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
          message: "Running registration job creator task",
          task: -> { Dependabot::Projects::Registration::JobCreator.call }
        },
        {
          message: "Running vulnerability database sync job creator task",
          task: -> { Github::Vulnerabilities::UpdateJobCreator.call }
        },
        {
          message: "Running log entry expiry value update task",
          task: -> { LogEntryExpiryUpdater.call }
        },
        {
          message: "Schedule background migrations",
          task: -> { BackgroundMigrationJob.set(wait: 1.minute).perform_later }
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
      SecurityVulnerabilityUpdateJob.perform_now
    end

    desc "Check db connection"
    task(check_db: :environment) do
      include ApplicationHelper

      Mongo::Logger.logger = Logger.new($stdout, level: :error)

      Mongoid
        .client(:default)
        .database_names
        .present?

      log(:info, "DB connection functional!")
    rescue StandardError => e
      log(:error, e.message)
      exit(1)
    end

    desc "Check redis connection"
    task(check_redis: :environment) do
      include ApplicationHelper

      RedisClient.config(**AppConfig.redis_config).new_client.with do |redis|
        redis.call("PING")
        redis.close
      end
      log(:info, "Redis connection functional!")
    rescue StandardError => e
      log(:error, e.message)
      exit(1)
    end

    desc "Check pending migrations"
    task(check_migrations: :environment) do
      include ApplicationHelper

      migrator = Mongoid::Migrator.new(:up, "db/migrate")
      pending_migrations = migrator.pending_migrations
      next log(:info, "No migrations are pending!") if pending_migrations.empty?

      raise("There are pending migrations: #{pending_migrations}")
    rescue StandardError => e
      log(:error, e.message)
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
      Job::Triggers::MergeRequestRecreate.call(args[:project], args[:mr_iid], args[:discussion_id])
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

      args[:projects].split(" ").each do |project_name|
        log(:info, "Registering project '#{project_name}'")
        Dependabot::Projects::Creator.call(project_name).tap { |project| Cron::JobSync.perform_later(project.name) }
      end
    end

    desc "Register single project for dependency updates with specific gitlab access token"
    task(:register_project, %i[project_name access_token] => :environment) do |_task, args|
      include ApplicationHelper

      project_name = args[:project_name]
      access_token = args[:access_token]

      log(:info, "Registering project '#{project_name}'")
      project = Dependabot::Projects::Creator.call(project_name, access_token: access_token)
      Cron::JobSync.perform_later(project.name)
    end

    desc "Create user"
    task(:create_user, %i[username password role] => :environment) do |_task, args|
      include ApplicationHelper

      username, password, role = args.values_at(:username, :password, :role)
      raise("username and password arguments required") unless username && password

      User.create!(username: username, password: password, role: role || "admin")
      log(:info, "Successfully created user '#{username}'")
    rescue Mongoid::Errors::Validations => e
      log(:error, e.summary)
    end

    desc "Delete user"
    task(:delete_user, [:username] => :environment) do |_task, args|
      include ApplicationHelper

      username = args[:username]
      raise("username argument required") unless username

      User.find_by(username: args[:username]).delete
      log(:info, "Successfully delete user '#{username}'")
    rescue Mongoid::Errors::DocumentNotFound
      log(:error, "User with username: #{args[:username]} not found!")
    end
  end
end

namespace :dependabot do
  desc "Update project dependencies"
  task(:update, %i[project package_ecosystem directory name run_id] => :environment) do |_task, args|
    include ApplicationHelper

    project, package_ecosystem, directory, name, run_id = args.values_at(
      :project, :package_ecosystem, :directory, :name, :run_id
    )

    if [project, package_ecosystem].any?(&:blank?)
      raise(ArgumentError, "project name and package ecosystem must be provided")
    end

    if !AppConfig.standalone? && directory.blank?
      raise(ArgumentError, "directory must be provided in non standalone mode")
    elsif AppConfig.standalone? && directory.blank? && name.blank?
      raise(ArgumentError, "directory or config entry name must be provided")
    end

    directories = if !AppConfig.standalone? || name.blank?
                    [directory]
                  else
                    log(:info, "Running updates for config entry: #{name}")
                    entries = Dependabot::Config::Fetcher.call(project).entries(
                      name: name, package_ecosystem: package_ecosystem
                    )
                    raise(ArgumentError, "No config entry found with name: #{name}") if entries.empty?

                    entries.map { |entry| entry[:directory] }
                  end

    log(:info, "Running updates for multiple directories: #{directories}") if directories.size > 1

    errors = directories.each_with_object([]) do |dir, err|
      err << Job::Triggers::DependencyUpdate.call(project, package_ecosystem, dir, run_id)
    end
    next if errors.flatten.empty?

    log(:error, "Update run contained errors, marking as failed!")
    exit(1)
  rescue StandardError => e
    log_error(e)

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
      :dependency_name, :project_name, :package_ecosystem
    )

    if AppConfig.standalone? && (dependency_name.blank? || project_name.blank? || package_ecosystem.blank?)
      raise(ArgumentError, "dependency name, project name and package ecosystem must be provided")
    elsif !AppConfig.standalone? && dependency_name.blank? && package_ecosystem.blank?
      raise(ArgumentError, "dependency name and package ecosystem must be provided")
    end

    Job::Triggers::SingleDependencyUpdate.call(
      dependency_name: dependency_name,
      package_ecosystem: package_ecosystem,
      project_name: project_name,
      directory: args[:directory],
      force_recreate: args[:force_recreate],
      ignore_rules: args[:ignore_rules]
    )
  rescue StandardError => e
    log_error(e)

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
end
# rubocop:enable Metrics/BlockLength
