# frozen_string_literal: true

module ApplicationHelper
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

    app_trace = backtrace.grep_v(%r{/vendor/|/gems/|/ruby/})
    log(:error, "App stacktrace:\n#{app_trace.join("\n")}", tags: tags) if app_trace.any? && with_stacktrace
    log(:debug, "Full stacktrace:\n#{backtrace.join("\n")}", tags: tags)
  end

  # Save dependency update error
  #
  # @param [StandardError] error
  # @return [void]
  def capture_error(error)
    log_error(error)
    UpdateFailures.add(error) if dependency_update_context?
  end

  # :reek:ControlParameter

  # Log tagged message with execution context
  #
  # @param [Symbol] level
  # @param [String] message
  # @param [Array] tags
  # @return [void]
  def log(level, message, tags: [], persist: true)
    context_tag = execution_context.then do |context|
      next if context.blank?

      job = context[:job]
      details = context.except(:job, :dependency, :component).values.join("=>")
      next job if details.blank?

      "#{job}: #{details}"
    end

    Rails.logger.tagged([context_tag, *tags].compact).send(level, message)
    UpdateLogs.add(level: level.to_s, message: message) if persist && dependency_update_context?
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
    RequestStore.fetch(:context) { [] }.push({ **context, component: AppConfig.app_component }.compact)
    RequestStore[:dependency_updates] = dependency_updates

    yield
  ensure
    RequestStore[:dependency_updates] = false
    RequestStore.store[:context].pop
  end

  # Dependency update job details
  #
  # @param [String] job
  # @param [String] project
  # @param [String] ecosystem
  # @param [String] directory
  # @return [Hash]
  def job_details(job:, project:, ecosystem:, directory:)
    directory = nil if directory && (directory == "/")

    { job: job, project: project, ecosystem: ecosystem, directory: directory }.compact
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
                  :execution_context,
                  :dependency_update_context?
end
