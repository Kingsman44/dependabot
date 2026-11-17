# frozen_string_literal: true

require "json"

class UpdaterConfig < ApplicationConfig
  # @return [String] docker compose deployment
  COMPOSE_DEPLOYMENT = "compose"
  # @return [String] kubernetes deployment
  K8S_DEPLOYMENT = "k8s"

  env_prefix :settings_

  attr_config :deploy_mode,
              :proxy_image,
              :updater_template_path,
              updater_image_pattern: "andrcuns/dependabot-gitlab-%<package_ecosystem>s:#{Version.fetch}",
              delete_updater_container: true,
              compose_updater_always_pull: false,
              # job configuration
              update_retry: 2,
              expire_run_data: 1.month.to_i,
              updater_container_startup_timeout: 180,
              updater_container_run_timeout: 2700,
              registry_auth_profiles: "{}",
              merge_request_timeout: 90,
              # credential proxy configuration
              credential_proxy_enabled: true,
              print_proxy_logs: false,
              github_access_token_configured: false,
              proxy_ca_cert_path: nil,
              proxy_config_path: "/tmp/dependabot/proxy/config.json"

  coerce_types merge_request_timeout: :integer!,
               updater_container_run_timeout: :integer!,
               updater_container_startup_timeout: :integer!

  # Registry authentication profiles configured by the service administrator
  #
  # @return [Hash<String, Hash>]
  def registry_auth_profiles
    profiles = super
    profiles = JSON.parse(profiles) if profiles.is_a?(String)
    raise ArgumentError, "SETTINGS__REGISTRY_AUTH_PROFILES must be a JSON object" unless profiles.is_a?(Hash)

    profiles.deep_stringify_keys
  rescue JSON::ParserError
    raise ArgumentError, "SETTINGS__REGISTRY_AUTH_PROFILES must be valid JSON"
  end

  # Maximum duration of an updater container run
  #
  # @return [Integer]
  def updater_container_run_timeout
    positive_timeout!(super, "UPDATER_CONTAINER_RUN_TIMEOUT")
  end

  # Maximum time to wait for an updater container to start
  #
  # @return [Integer]
  def updater_container_startup_timeout
    positive_timeout!(super, "UPDATER_CONTAINER_STARTUP_TIMEOUT")
  end

  # @return [Integer] timeout in seconds for merge request creation and updates
  def merge_request_timeout
    positive_timeout!(super, "MERGE_REQUEST_TIMEOUT")
  end

  # Deployed via docker compose
  #
  # @return [Boolean]
  def compose_deployment?
    deploy_mode == COMPOSE_DEPLOYMENT
  end

  # Deployment via k8s
  #
  # @return [Boolean]
  def k8s_deployment?
    deploy_mode == K8S_DEPLOYMENT
  end

  # Amount of tries for update job
  #
  # @return [Numeric, Boolean]
  def job_retries
    update_retry.is_a?(Numeric) ? update_retry : 0
  end

  def updater_container?
    AppConfig.app_component == "updater"
  end

  # App deployment mode
  #
  # @return [String]
  def deploy_mode
    mode = super
    raise("Deploy mode must be set via 'SETTINGS__DEPLOY_MODE' env variable!") unless mode
    raise(<<~ERR.strip) unless container_deployment?(mode)
      Unsupported deploy mode: #{mode}, must be set to '#{COMPOSE_DEPLOYMENT}' or '#{K8S_DEPLOYMENT}' via 'SETTINGS__DEPLOY_MODE' environment variable
    ERR

    mode
  end

  # Updater template
  #
  # @return [String]
  def updater_template_path
    return super if super
    return "docker-compose.yml" if AppConfig.standalone? || compose_deployment?
    raise("Updater template must be set via 'SETTINGS__UPDATER_TEMPLATE_PATH'") if k8s_deployment?
  end

  # Proxy image
  #
  # @return [String] proxy image
  def proxy_image
    return super if super.present?
    return @proxy_image if defined?(@proxy_image)

    image = YAML.load_file(Rails.root.join("config/configs/proxy/values.yaml"))["image"]
    @proxy_image = "#{image['repository']}:#{image['tag']}"
  end

  alias_method :credential_proxy_enabled?, :credential_proxy_enabled

  private

  def positive_timeout!(timeout, setting)
    raise ArgumentError, "SETTINGS__#{setting} must be positive" unless timeout.positive?

    timeout
  end

  # Production deployment
  #
  # @param [String] mode
  # @return [Boolean]
  def container_deployment?(mode)
    [COMPOSE_DEPLOYMENT, K8S_DEPLOYMENT].include?(mode)
  end
end
