# frozen_string_literal: true

# Credentials configuration
#
class CredentialsConfig < ApplicationConfig
  class ConfigurationError < StandardError; end

  env_prefix :settings_

  attr_config :gitlab_access_token,
              :github_access_token,
              :gitlab_auth_token

  # Custom token check for updater component with dependency proxy enabled
  #
  # @param [String] token
  # @param [String] warn_msg
  # @return [Boolean]
  def self.token_missing?(token, warn_msg)
    return token.blank? unless UpdaterConfig.credential_proxy_enabled? && AppConfig.app_component == "updater"
    return false unless token.nil?

    log(:warn, warn_msg)
    true
  end

  # Global gitlab access token
  #
  # @return [String]
  def gitlab_access_token
    return @gitlab_access_token if defined?(@gitlab_access_token)
    return @gitlab_access_token = super unless AppConfig.standalone? || service_mode_component?

    validate_token!(super)

    @gitlab_access_token = super
  end

  private

  # Service mode component
  #
  # @return [Boolean]
  def service_mode_component?
    Rails.env.production? && %w[web worker updater].include?(AppConfig.app_component)
  end

  def validate_token!(token)
    return if token.present?
    # When credential proxy is enabled, token is stripped inside updater container
    return if AppConfig.app_component == "updater" && UpdaterConfig.credential_proxy_enabled?

    raise(ConfigurationError, "GitLab access token is required in production and standalone modes!")
  end
end
