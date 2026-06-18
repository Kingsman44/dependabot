# frozen_string_literal: true

module Standalone
  class ProxyConfigWriter < ApplicationService
    CONFIG_PATH = "/tmp/dependabot/proxy/config.json"
    CA_CERT_PATH = "/tmp/dependabot/proxy/ca.crt"

    def initialize(run_id: ENV.fetch("DEPENDABOT_JOB_ID"))
      @run_id = run_id
    end

    # @return [Dependabot::Proxy::Config]
    def call
      FileUtils.mkdir_p(File.dirname(CONFIG_PATH))
      File.write(CONFIG_PATH, proxy_config.config_json)
      File.write(CA_CERT_PATH, proxy_config.ca_cert)
      proxy_config
    end

    private

    attr_reader :run_id

    # @return [Dependabot::Proxy::Config]
    def proxy_config
      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(project.gitlab_access_token, metadata: false),
        registries: configuration.allowed_registries(allowed_registries_pattern, metadata: false)
      )
    end

    # @return [Update::Run]
    def run
      @run ||= Update::Run.includes(job: :project).find(run_id)
    end

    # @return [Update::Job]
    def update_job
      run.job
    end

    # @return [Project]
    def project
      update_job.project
    end

    # @return [Configuration]
    def configuration
      project.configuration || raise("Missing project configuration for #{project.name}")
    end

    # @return [String, Array<String>]
    def allowed_registries_pattern
      registries = Array(config_entry[:registries]).uniq

      registries.include?("*") ? "*" : registries
    end

    # @return [Hash]
    def config_entry
      @config_entry ||= configuration.entry(
        name: update_job.name,
        package_ecosystem: update_job.package_ecosystem,
        directory: update_job.directory
      )
    end
  end
end
