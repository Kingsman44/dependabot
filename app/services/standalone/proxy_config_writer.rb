# frozen_string_literal: true

module Standalone
  class ProxyConfigWriter < ApplicationService
    def initialize(update_job)
      @update_job = update_job
    end

    # @return [Dependabot::Proxy::Config]
    def call
      FileUtils.mkdir_p(File.dirname(proxy_config_path))
      File.write(proxy_config_path, proxy_config.config_json)
      # Write proxy CA cert if path is configured
      File.write(proxy_ca_cert_path, proxy_config.ca_cert) if proxy_ca_cert_path

      proxy_config
    end

    private

    delegate :proxy_config_path, :proxy_ca_cert_path, to: UpdaterConfig

    attr_reader :update_job

    # @return [Dependabot::Proxy::Config]
    def proxy_config
      @proxy_config ||= Dependabot::Proxy::Context.call(
        credentials: Credentials.call(nil, metadata: false),
        registries: configuration.allowed_registries(allowed_registries_pattern, metadata: false)
      )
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
