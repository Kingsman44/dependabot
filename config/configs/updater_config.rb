# frozen_string_literal: true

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
              # credential proxy configuration
              credential_proxy_enabled: true,
              print_proxy_logs: false,
              github_access_token_configured: false,
              proxy_ca_cert_path: nil,
              proxy_config_path: "/tmp/dependabot/proxy/config.json"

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

  # Is credential proxy enabled
  #
  # @return [Boolean]
  def credential_proxy_enabled
    return @credential_proxy_enabled if defined?(@credential_proxy_enabled)
    return super if super

    ApplicationHelper.log(:warn, <<~WARN.strip)
      Credential proxy is disabled. Updater job JSON contains credential metadata only, so private repository or registry access requires proxy support.
    WARN
    @credential_proxy_enabled = false
  end
  alias_method :credential_proxy_enabled?, :credential_proxy_enabled

  # Proxy image
  #
  # @return [String] proxy image
  def proxy_image
    return super if super.present?
    return @proxy_image if defined?(@proxy_image)

    image = YAML.load_file(Rails.root.join("config/configs/proxy/values.yaml"))["image"]
    @proxy_image = "#{image['repository']}:#{image['tag']}"
  end

  private

  # Production deployment
  #
  # @param [String] mode
  # @return [Boolean]
  def container_deployment?(mode)
    [COMPOSE_DEPLOYMENT, K8S_DEPLOYMENT].include?(mode)
  end
end
