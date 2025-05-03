# frozen_string_literal: true

class UpdaterConfig < ApplicationConfig
  # @return [String] docker compose deployment
  COMPOSE_DEPLOYMENT = "compose"
  # @return [String] kubernetes deployment
  K8S_DEPLOYMENT = "k8s"
  # @return [String] plain sidekiq deployment used for testing
  SIDEKIQ_DEPLOYMENT = "sidekiq"

  env_prefix :settings_

  attr_config :updater_image_pattern,
              :deploy_mode,
              updater_template_path: nil,
              delete_updater_container: true,
              compose_updater_always_pull: false,
              # job configuration
              update_retry: 2,
              expire_run_data: 1.month.to_i,
              updater_container_startup_timeout: 180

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
    update_retry.is_a?(Numeric) ? update_retry : update_retry == "true"
  end

  # App deployment mode
  #
  # @return [String]
  def deploy_mode
    mode = super
    raise("Deploy mode must be set via 'SETTINGS__DEPLOY_MODE' env variable!") unless mode
    raise(<<~ERR.strip) unless container_deployment?(mode) || test_deployment?(mode)
      Unsupported deploy mode: #{mode}, must be set to '#{COMPOSE_DEPLOYMENT}' or '#{K8S_DEPLOYMENT}' via 'SETTINGS__DEPLOY_MODE' environment variable
    ERR

    mode
  end

  # Updater template
  #
  # @return [String]
  def updater_template_path
    return super if super
    return "docker-compose.yml" if compose_deployment?
    raise("Updater template must be set via 'SETTINGS__UPDATER_TEMPLATE_PATH'") if k8s_deployment?
  end

  private

  # Production deployment
  #
  # @param [String] mode
  # @return [Boolean]
  def container_deployment?(mode)
    [COMPOSE_DEPLOYMENT, K8S_DEPLOYMENT].include?(mode)
  end

  # :reek:ControlParameter

  # Test deployment
  #
  # @param [String] mode
  # @return [Boolean]
  def test_deployment?(mode)
    mode == SIDEKIQ_DEPLOYMENT && Rails.env.test?
  end
end
