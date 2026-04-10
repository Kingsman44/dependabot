# frozen_string_literal: true

require "yaml"
require "open3"

module Container
  module Compose
    # :reek:RepeatedConditional
    class Runner < RunnerBase
      USER_PROXY_VARS = %w[http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY].freeze

      # @param proxy_config [Dependabot::Proxy::Config, nil] proxy configuration when credential proxy is enabled
      # @param deny_vars [Array<String>] env var names to strip from updater compose environment
      def initialize(proxy_config: nil, deny_vars: [], **rest)
        super(**rest)

        @proxy_config = proxy_config
        @deny_vars = [*deny_vars, "SSL_CERT_FILE"]
      end

      def call
        super

        log(:info, "Creating updater container using image '#{updater_image}'")
        pull_updater_image
        run_update
      ensure
        run_teardown! if proxy_config
      end

      private

      attr_reader :proxy_config, :deny_vars

      # Raw compose yml
      #
      # @return [Hash]
      def compose_yml
        @compose_yml ||= YAML.load_file(UpdaterConfig.updater_template_path, aliases: true)
      end

      # Full compose configuration with updater and optional proxy services
      #
      # @return [Hash]
      def compose_conf
        @compose_conf ||= {
          "services" => {
            "updater" => updater_service,
            "proxy" => proxy_service_definition
          }.compact
        }.to_yaml
      end

      # Updater service configuration
      #
      # @return [Hash]
      def updater_service
        compose_yml["x-updater"].then do |conf|
          env = conf["environment"].except(*deny_vars).merge("SETTINGS__METRICS" => "false")
          env["CUSTOM_CA_CERT"] = encoded_custom_cert if encoded_custom_cert
          # Set token to blank value to avoid warning about missing token when credential proxy is enabled
          env["SETTINGS__GITHUB_ACCESS_TOKEN"] = "" if proxy_config && CredentialsConfig.github_access_token.present?
          env.merge!(proxy_env_vars) if proxy_config

          service = { "image" => updater_image, **conf.merge("environment" => env) }
          service["depends_on"] = { "proxy" => { "condition" => "service_started" } } if proxy_config
          service
        end
      end

      # @return [Hash]
      def proxy_service_definition
        return unless proxy_config

        env = { "PROXY_CONFIG" => base_encode(proxy_config.config_json), **user_proxy_env }
        env["PROXY_CUSTOM_CA_CERT"] = base_encode(proxy_config.custom_cert) if proxy_config.custom_cert

        {
          "image" => proxy_config.proxy_image,
          "network_mode" => "host",
          "cap_drop" => ["ALL"],
          "command" => ["-addr", ":#{proxy_port}"],
          "environment" => env
        }
      end

      # Proxy env vars to inject into updater service
      #
      # @return [Hash]
      def proxy_env_vars
        {
          "http_proxy" => "http://localhost:#{proxy_port}",
          "https_proxy" => "http://localhost:#{proxy_port}",
          "PROXY_CA_CERT" => base_encode(proxy_config.ca_cert)
        }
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

      # Updater docker image
      #
      # @return [String]
      def updater_image
        @updater_image ||= format(UpdaterConfig.updater_image_pattern, package_ecosystem: package_ecosystem)
      end

      # Compose run command
      #
      # @return [Array]
      def compose_run_cmd
        cmd_base = [
          "docker", "compose", "-f", "-", "run", "--no-TTY", "--quiet-pull",
          "--name", "updater-#{package_ecosystem}-#{unique_name_postfix}"
        ]

        [*cmd_base, "updater", "bundle", "exec", "rake", rake_task]
      end

      # Force pull updater image
      #
      # @return [void]
      def pull_updater_image
        return unless UpdaterConfig.compose_updater_always_pull?

        log(:debug, "Pulling updater image")
        run_shell_cmd(["docker", "pull", "--quiet", updater_image], print_output: false)
      end

      # Run dependency update
      #
      # @return [void]
      def run_update
        log(:debug, "Using following configuration for updater container:\n#{compose_conf}")
        run_shell_cmd(compose_run_cmd, stdin_data: compose_conf)
      end

      # Collect proxy logs and stop proxy service after run completes
      #
      # @return [void]
      def run_teardown!
        collect_proxy_logs
        compose_rm
      end

      # @return [void]
      def collect_proxy_logs
        log(:info, "Collecting proxy logs")
        out = run_shell_cmd(["docker", "compose", "-f", "-", "logs", "proxy", "--no-color", "--no-log-prefix"],
                            stdin_data: compose_conf,
                            print_output: false)

        Dependabot::Proxy::LogParser.call(out).each do |entry|
          log(UpdaterConfig.print_proxy_logs ? :info : :debug, entry[:message], tags: ["proxy"], persist: false)
          UpdateLogs.add(**entry)
        end
      rescue StandardError => e
        log(:warn, "Failed to collect proxy logs: #{e.message}")
      end

      # @return [void]
      def compose_rm
        return unless UpdaterConfig.delete_updater_container?

        log(:info, "Removing updater container")
        run_shell_cmd(["docker", "compose", "-f", "-", "rm"], stdin_data: compose_conf)
      rescue StandardError => e
        log(:warn, "Failed to remove updater container: #{e.message}")
      end

      # Base64-encoded custom SSL cert for updater container
      #
      # @return [String, nil]
      def encoded_custom_cert
        return @encoded_custom_cert if defined?(@encoded_custom_cert)
        return @encoded_custom_cert = base_encode(proxy_config.custom_cert) if proxy_config&.custom_cert

        cert_file = ENV["SSL_CERT_FILE"]
        return @encoded_custom_cert = nil unless cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)

        @encoded_custom_cert = base_encode(File.read(cert_file))
      end

      # @param value [String]
      # @return [String]
      def base_encode(value)
        Base64.strict_encode64(value)
      end
    end
  end
end
