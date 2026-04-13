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
      def initialize(proxy_config: nil, deny_vars: [], **rest)
        super(**rest)

        @deny_vars = [*deny_vars, "SSL_CERT_FILE"]
        @proxy_config = proxy_config
      end

      private

      attr_reader :proxy_config, :deny_vars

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
          env = service["environment"]
                .except(*deny_vars, *USER_PROXY_VARS)
                .merge({ **proxy_env_vars, **github_token_env_var })

          service.merge({
            "depends_on" => { "proxy" => { "condition" => "service_healthy" } },
            "environment" => env
          })
        end
      end

      # Proxy service configuration
      #
      # @return [Hash]
      def proxy_service
        {
          "image" => proxy_config.proxy_image,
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
            "PROXY_CONFIG" => base_encode(proxy_config.config_json),
            "PROXY_CUSTOM_CA_CERT" => encoded_custom_cert,
            **user_proxy_env
          }.compact
        }
      end

      # Proxy env vars to inject into updater service
      #
      # @return [Hash]
      def proxy_env_vars
        {
          "http_proxy" => "http://localhost:#{proxy_port}",
          "https_proxy" => "http://localhost:#{proxy_port}"
        }
      end

      # Add blank github access token if configure to prevent skipping github related tasks like vulnerability fetching
      #
      # @return [Hash]
      def github_token_env_var
        return {} if CredentialsConfig.github_access_token.nil?

        { "SETTINGS__GITHUB_ACCESS_TOKEN" => "" }
      end

      # Cert related variables
      #
      # @return [Hash]
      def cert_env_vars
        { "PROXY_CA_CERT" => base_encode(proxy_config.ca_cert) }
      end

      # Collect user-defined proxy env vars to forward to proxy container
      #
      # @return [Hash]
      def user_proxy_env
        USER_PROXY_VARS.each_with_object({}) { |var, hash| hash[var] = ENV[var] if ENV[var].present? }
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

      # Run dependency update
      #
      # @return [void]
      def run_update
        log(:info, "Starting proxy container using image '#{proxy_config.proxy_image}'")
        cmd = [*cmd_base, "up", "-d", "--scale", "updater=0"]
        cmd.push("--pull", "always") if compose_updater_always_pull?
        run_shell_cmd(cmd, stdin_data: compose_conf)

        super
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

      # @param value [String]
      # @return [String]
      def base_encode(value)
        Base64.strict_encode64(value)
      end
    end
  end
end
