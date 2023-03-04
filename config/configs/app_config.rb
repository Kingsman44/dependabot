# frozen_string_literal: true

class AppConfig < ApplicationConfig
  URL_REGEXP = %r{^(.*?)(/+)?$}

  env_prefix :settings_

  attr_config :dependabot_url,
              gitlab_url: "https://gitlab.com",
              gitlab_api_max_retry: 3,
              gitlab_api_max_retry_interval: 1,
              standalone: false,
              log_level: "info",
              log_color: false,
              log_stdout: true,
              create_project_hook: true,
              # mr command prefix
              commands_prefix: "$dependabot",
              # update job configuration
              update_retry: 2,
              expire_run_data: 1.month.to_i,
              # /metrics endpoint
              metrics: false,
              # project registration
              project_registration: "manual",
              project_registration_cron: "0 6 * * *",
              project_registration_namespace: nil,
              project_registration_allow_pattern: nil,
              project_registration_ignore_pattern: nil,
              project_registration_run_on_boot: false,
              # sentry configuration
              sentry_traces_sample_rate: 0.0,
              sentry_ignored_errors: nil,
              # authentication
              anonymous_access: true

  # Gitlab url with removed trailing slash
  #
  # @return [String]
  def gitlab_url
    sanitize_url(super)
  end

  # Dependabot url with removed trailing slash
  #
  # @return [String]
  def dependabot_url
    sanitize_url(super)
  end

  # Configurable sidekiq retry
  #
  # @return [Numeric, Boolean]
  def sidekiq_retry
    update_retry.is_a?(Numeric) ? update_retry : update_retry == "true"
  end

  # Deployment integrated with gitlab
  #
  # @return [Boolean]
  def integrated?
    dependabot_url && create_project_hook
  end

  # App running in service mode
  #
  # @return [Boolean]
  def service_mode?
    !standalone
  end

  def project_registration_allow_pattern
    if ENV["SETTINGS__PROJECT_REGISTRATION_NAMESPACE"]
      ApplicationHelper.log(:warn, <<~MSG)
        Setting PROJECT_REGISTRATION_NAMESPACE is deprecated and has been renamed to PROJECT_REGISTRATION_ALLOWED_PATTERN
      MSG

      return project_registration_namespace
    end

    super
  end

  # Redis configuration
  #
  # @return [Hash]
  def redis_config
    @redis_config ||= {
      password: ENV["REDIS_PASSWORD"],
      timeout: (ENV["REDIS_TIMEOUT"] || 1).to_i,
      reconnect_attempts: 2,
      logger: DependabotLogger.logger(source: "redis", logdev: :file)
    }
  end

  private

  # Remove trailing slash from url
  #
  # @param [String] url
  # @return [URI]
  def sanitize_url(url)
    return unless url

    URI.parse(url.match(URL_REGEXP)[1])
  end
end
