# frozen_string_literal: true

module ApplicationHelper
  # Initialize gitlab client with project specific token
  #
  # @param [Project] project
  # @return [void]
  def init_gitlab(project)
    token = project.gitlab_access_token
    return unless token

    log(:debug, "Initializing gitlab client with project specific token")
    Gitlab::ClientWithRetry.client_access_token = token
  end

  # Get gitlab client
  #
  # @return [Gitlab::Client]
  def gitlab
    Gitlab::ClientWithRetry.current
  end

  # :reek:ControlParameter

  # Find project by name
  #
  # @param [Hash] args
  # @return [Project]
  def find_project(raise_on_missing: false, **args)
    Project.find_by(**args)
  rescue ActiveRecord::RecordNotFound => e
    raise e if raise_on_missing

    nil
  end

  # Fetch configuration entry for specific package ecosystem and directory
  #
  # @param [Configuration] configuration
  # @param [String] package_ecosystem
  # @param [String] directory
  # @param [String] config_name
  # @return [Hash]
  def configuration_entry(configuration, package_ecosystem, directory, config_name = nil)
    search_args = { package_ecosystem: package_ecosystem, directory: directory, name: config_name }.compact
    entry = configuration.entry(**search_args)
    return entry if entry

    raise("Configuration is missing entry with package-ecosystem: #{package_ecosystem}, directory: #{directory}")
  end

  # :reek:ControlParameter

  # Log error message and backtrace
  #
  # @param [StandardError] error
  # @param [String] message_prefix
  # @return [void]
  def log_error(error, message_prefix: nil, with_stacktrace: true)
    Sentry.capture_exception(error)

    msg = message_prefix ? "#{message_prefix}, error: #{error}" : error.message
    backtrace = error.backtrace
    tags = [error.class.name]
    log(:error, msg, tags: tags)
    return unless backtrace

    app_trace = backtrace.grep_v(%r{/vendor/|/gems/|/ruby/|Kernel#tap})
    log(:error, "App stacktrace:\n#{app_trace.join("\n")}", tags: tags) if app_trace.any? && with_stacktrace
    log(:debug, "Full stacktrace:\n#{backtrace.join("\n")}", tags: tags)
  end

  # Save dependency update error
  #
  # @param [StandardError] error
  # @return [void]
  def capture_error(error)
    log_error(error)
  end

  # :reek:ControlParameter

  # Log tagged message with execution context
  #
  # @param [Symbol] level
  # @param [String, nil] message
  # @param [Array] tags
  # @return [nil]
  def log(level, message, tags: [], persist: true, app_component: nil)
    return unless message

    c_tags = app_component ? context_tags&.merge(app_component: app_component) : context_tags

    Rails.logger.tagged([*c_tags&.values, *tags].compact).send(level, message)
    add_log_entry(level: level.to_s, message: message) if persist && dependency_update_context?
    nil
  end

  # Add log entry to current request context
  #
  # @param [String] level
  # @param [String] message
  # @param [Time] timestamp
  # @param [String] app_component
  # @return [void]
  def add_log_entry(level:, message:, timestamp: Time.zone.now, app_component: AppConfig.app_component)
    Current.update_logs.push({
      timestamp: timestamp,
      level: level,
      message: message,
      app_component: app_component
    })
  end

  # Context tags
  #
  # @return [Hash]
  def context_tags
    return if execution_context.blank?

    execution_context.slice(:job, :app_component).compact
  end

  # Currently stored execution context
  #
  # @return [Hash]
  def execution_context
    RequestStore.fetch(:context) { [] }.last || {}
  end

  # Process is running within dependency update job context
  #
  # @return [Boolean]
  def dependency_update_context?
    RequestStore[:dependency_updates]
  end

  # Run block within execution context
  #
  # @param [Hash] context
  # @param [Boolean] dependency_updates
  # @return [void]
  def run_within_context(context, dependency_updates: false)
    RequestStore.fetch(:context) { [] }.push({ **context, app_component: AppConfig.app_component }.compact)
    RequestStore[:dependency_updates] = dependency_updates

    yield
  ensure
    RequestStore[:dependency_updates] = false
    RequestStore.store[:context].pop
  end

  # Execute block without reporting errors to Sentry
  #
  # The exception must be captured inside the scope so Sentry marks it as already
  # captured via CAPTURED_SIGNATURE. Without this, the exception propagates out of
  # with_scope (which pops the nil processor in its ensure), and is later caught by
  # the job framework outside the scope where suppression is no longer active.
  #
  # @return [void]
  def with_ignored_sentry_error
    Sentry.with_scope do |scope|
      scope.add_event_processor { |_event, _hint| nil }

      begin
        yield
      rescue => e # rubocop:disable Style/RescueStandardError
        Sentry.capture_exception(e)
        raise
      end
    end
  end

  # Update run
  #
  # @return [Update::Run]
  def update_run
    Update::Run.find(ENV.fetch("DEPENDABOT_JOB_ID").to_i)
  end

  module_function :gitlab,
                  :log,
                  :log_error,
                  :add_log_entry,
                  :execution_context,
                  :context_tags,
                  :dependency_update_context?
end
