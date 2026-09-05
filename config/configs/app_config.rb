# frozen_string_literal: true

class AppConfig < ApplicationConfig
  URL_REGEXP = %r{^(.*?)(/+)?$}

  env_prefix :settings_

  attr_config :dependabot_url,
              internal_api_url: "http://localhost:3000",
              gitlab_url: "https://gitlab.com",
              gitlab_api_max_retry: 3,
              gitlab_api_max_retry_interval: 1,
              log_level: "info",
              log_color: false,
              log_stdout: true,
              create_project_hook: true,
              # mr command prefix
              commands_prefix: "$dependabot",
              # /metrics endpoint
              metrics: false,
              # project registration
              project_registration: "manual",
              project_registration_cron: "0 6 * * *",
              project_registration_allow_pattern: nil,
              project_registration_ignore_pattern: nil,
              project_registration_run_on_boot: false,
              # sentry configuration
              sentry_traces_sample_rate: 0.0,
              sentry_profiles_sample_rate: 0.0,
              sentry_ignored_errors: nil,
              sentry_structured_logging_enabled: false,
              # authentication
              anonymous_access: true,
              # force ssl
              force_ssl: false,
              # application component
              app_component: nil,
              # ui configs
              ui_login_rate_limit: 10,
              ui_projects_per_page: 10

  # Gitlab url with removed trailing slash
  #
  # @return [URI]
  def gitlab_url
    sanitize_url(super)
  end

  # Dependabot url with removed trailing slash
  #
  # @return [String]
  def dependabot_url
    sanitize_url(super)
  end

  # Internal callback API url with removed trailing slash and correct scheme
  #
  # @return [String]
  def internal_api_url
    uri = sanitize_url(super)
    return unless uri

    scheme = force_ssl ? "https" : uri.scheme
    port = uri.port == uri.default_port ? "" : ":#{uri.port}"
    "#{scheme}://#{uri.host}#{port}"
  end

  # Enable metrics
  #
  # @return [Boolean]
  def metrics?
    service_mode? && metrics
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
    !standalone?
  end

  # App standalone mode
  #
  # @return [Boolean]
  def standalone?
    Rails.env.standalone? || standalone
  end

  # Rails max threads
  #
  # @return [Integer]
  def max_threads
    ENV.fetch("RAILS_MAX_THREADS", 5).to_i
  end

  # Ignored exceptions for sentry
  #
  # @return [Array]
  def sentry_ignored_errors
    return [] unless super

    (super.is_a?(Array) ? super : [super]).map(&:strip)
  end

  private

  attr_config :standalone

  # Remove trailing slash from url
  #
  # @param [String] url
  # @return [URI]
  def sanitize_url(url)
    return unless url

    URI.parse(url.match(URL_REGEXP)[1])
  end
end
