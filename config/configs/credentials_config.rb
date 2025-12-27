# frozen_string_literal: true

# :reek:InstanceVariableAssumption

# Credentials configuration
#
class CredentialsConfig < ApplicationConfig
  class ConfigurationError < StandardError; end

  env_prefix :settings_

  attr_config :gitlab_access_token,
              :github_access_token,
              :gitlab_auth_token

  # Global gitlab access token
  #
  # @return [String]
  def gitlab_access_token
    return @gitlab_access_token if defined?(@gitlab_access_token)
    return @gitlab_access_token = super unless AppConfig.standalone? || service_mode_component?
    raise(ConfigurationError, "GitLab access token is required in production and standalone modes!") if super.blank?

    @gitlab_access_token = super
  end

  private

  # Service mode component
  #
  # @return [Boolean]
  def service_mode_component?
    Rails.env.production? && %w[web worker updater].include?(AppConfig.app_component)
  end
end
