# frozen_string_literal: true

module Container
  module Compose
    # :reek:ModuleInitialize

    # Proxy concern prepended to Runner when credential proxy is enabled.
    #
    # Adds a proxy sidecar service to the compose configuration, injects proxy env vars into the updater
    # and handles log collection from proxy container after run completion
    #
    module Proxy
      USER_PROXY_VARS = %w[http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY].freeze

      # @param proxy_config [Dependabot::Proxy::Config, nil] proxy configuration when credential proxy is enabled
      # @param deny_vars [Array<String>] env var names to strip from updater compose environment
      def initialize(proxy_config: nil, **rest)
        super(**rest)

        @proxy_config = proxy_config
      end

      private

      attr_reader :proxy_config

      def proxy_url
        @proxy_url ||= "http://localhost:#{proxy_port}"
      end

      # Allocate a free ephemeral port for the proxy to listen on.
      # Binds to port 0 so the OS assigns a guaranteed-free port.
      #
      # @return [Integer]
      def proxy_port
        @proxy_port ||= begin
          server = TCPServer.new("127.0.0.1", 0)
          server.addr[1]
        ensure
          server&.close
        end
      end

      # Adds proxy service alongside updater
      #
      # @return [String]
      def compose_conf
        @compose_conf ||= {
          "services" => {
            "updater" => updater_service,
            "proxy" => proxy_service
          }
        }.to_yaml
      end

      # Extends updater service with proxy env vars and dependency
      #
      # @return [Hash]
      def updater_service
        super.then do |service|
          service.merge({
            "depends_on" => { "proxy" => { "condition" => "service_healthy" } },
            "environment" => updater_env
          })
        end
      end

      # Updater container environment
      #
      # @return [Hash]
      def updater_env
        super.except(*secret_env_vars, *USER_PROXY_VARS).merge({
          "http_proxy" => proxy_url,
          "HTTP_PROXY" => proxy_url,
          "https_proxy" => proxy_url,
          "HTTPS_PROXY" => proxy_url,
          "SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED" => CredentialsConfig.github_access_token.present?.to_s
        })
      end

      # Proxy service configuration
      #
      # @return [Hash]
      def proxy_service
        {
          "image" => UpdaterConfig.proxy_image,
          "network_mode" => "host",
          "cap_drop" => ["ALL"],
          "command" => ["-addr", ":#{proxy_port}"],
          "healthcheck" => {
            "test" => ["CMD-SHELL", "nc -z localhost #{proxy_port}"],
            "interval" => "1s",
            "timeout" => "2s",
            "retries" => 10
          },
          "environment" => {
            "PROXY_CONFIG" => encrypt_for_proxy(proxy_config.config_json),
            "PROXY_CUSTOM_CA_CERT" => encoded_custom_cert,
            "SECRET_KEY_BASE" => Rails.application.secret_key_base,
            **user_proxy_env
          }.compact
        }
      end

      # Cert related variables
      #
      # @return [Hash]
      def cert_env_vars
        { "PROXY_CA_CERT" => encrypt_for_proxy(proxy_config.ca_cert) }
      end

      # Encoded custom cert for proxy container
      #
      # @return [String, nil]
      def encoded_custom_cert
        cert_file = ENV[Container::Compose::Runner::SSL_CERT_FILE_VAR_NAME]
        return unless cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)

        base_encode(File.read(cert_file))
      end

      # Collect user-defined proxy env vars to forward to proxy container
      #
      # @return [Hash]
      def user_proxy_env
        USER_PROXY_VARS.each_with_object({}) { |var, hash| hash[var] = ENV[var] if ENV[var].present? }
      end

      # Collect proxy logs and remove proxy service after run completes
      #
      # @return [void]
      def run_teardown!
        collect_proxy_logs

        super
      end

      # @return [void]
      def collect_proxy_logs
        log(:info, "Collecting proxy logs")
        out = run_shell_cmd(
          [*cmd_base, "logs", "proxy", "--no-color", "--no-log-prefix"],
          stdin_data: compose_conf,
          stream_output: false
        )

        Dependabot::Proxy::LogParser.call(out).each do |entry|
          log(print_proxy_logs ? :info : :debug, entry[:message], tags: ["proxy"], persist: false)
          UpdateLogs.add(**entry, app_component: "proxy")
        end
      rescue StandardError => e
        log(:warn, "Failed to collect proxy logs: #{e.message}")
      end
    end
  end
end
