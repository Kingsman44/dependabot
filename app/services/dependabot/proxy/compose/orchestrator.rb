# frozen_string_literal: true

require "open3"

module Dependabot
  module Proxy
    module Compose
      # Manages the credential proxy container lifecycle for Compose-based dependency updates.
      #
      # Creates a Docker network, starts the proxy container with credentials config and CA certs,
      # yields the proxy URL to the caller, then collects logs and cleans up.
      #
      # @example
      #   Orchestrator.call(
      #     proxy_config: config,
      #     container_name: "proxy-bundler-abc",
      #     network_name: "dependabot-proxy-abc"
      #   ) do |proxy_url|
      #     run_updater(proxy_url)
      #   end
      #
      class Orchestrator < ApplicationService
        include ShellCommand

        PROXY_PORT = 1080
        CONFIG_PATH = "/config.json"
        CA_CERT_PATH = "/usr/local/share/ca-certificates/proxy-ca.crt"
        CA_KEY_PATH = "/etc/ssl/private/proxy-ca.key"
        USER_PROXY_VARS = %w[http_proxy https_proxy no_proxy HTTP_PROXY HTTPS_PROXY NO_PROXY].freeze

        def self.call(**, &)
          new(**).call(&)
        end

        # @param proxy_config [Dependabot::Proxy::Config] assembled proxy data
        # @param container_name [String] name for the proxy container
        # @param network_name [String] Docker network name
        def initialize(proxy_config:, container_name:, network_name:)
          @proxy_config = proxy_config
          @container_name = container_name
          @network_name = network_name
        end

        # Starts proxy, yields proxy URL, then cleans up
        #
        # @yield [String] proxy URL (http://container_name:port)
        # @return [void]
        def call
          create_network
          start_container

          yield(proxy_url)
        ensure
          collect_logs
          cleanup
        end

        private

        attr_reader :proxy_config, :container_name, :network_name

        # @return [String]
        def proxy_url
          @proxy_url ||= "http://#{container_name}:#{PROXY_PORT}"
        end

        # Create the Docker network for proxy communication
        #
        # @return [void]
        def create_network
          log(:info, "Creating proxy network '#{network_name}'")
          run_shell_cmd(["docker", "network", "create", network_name], print_output: false)
        end

        # Create, copy files into, and start the proxy container
        #
        # @return [void]
        def start_container
          log(:info, "Starting credential proxy container '#{container_name}'")
          pull_proxy_image
          create_proxy_container
          copy_files
          start_proxy_container
        end

        # Pull proxy image
        #
        # @return [void]
        def pull_proxy_image
          log(:debug, "Pulling proxy image '#{proxy_config.proxy_image}'")
          run_shell_cmd(["docker", "pull", "--quiet", proxy_config.proxy_image], print_output: false)
        end

        # Create proxy container
        #
        # @return [void]
        def create_proxy_container
          log(:debug, "Creating proxy container")
          run_shell_cmd(
            [
              "docker", "create",
              "--name", container_name,
              "--network", network_name,
              "--entrypoint", "sh",
              "--cap-drop", "ALL",
              *env_args,
              *cert_volume_args,
              proxy_config.proxy_image, "-c", "update-ca-certificates 2>/dev/null; exec /update-job-proxy"
            ],
            print_output: false
          )
        end

        # Start proxy container
        #
        # @return [void]
        def start_proxy_container
          log(:debug, "Starting proxy container '#{container_name}'")
          run_shell_cmd(["docker", "start", container_name], print_output: false)
        end

        # Forward user proxy env vars to the proxy container
        #
        # @return [Array<String>]
        def env_args
          USER_PROXY_VARS.each_with_object([]) do |var, args|
            value = ENV[var]
            next if value.blank?

            args.push("-e", "#{var}=#{value}")
          end
        end

        # Bind-mount custom SSL cert into the proxy container
        #
        # @return [Array<String>]
        def cert_volume_args
          cert = proxy_config.cert_file
          return [] unless cert && File.file?(cert) && !File.empty?(cert)

          ["-v", "#{cert}:/usr/local/share/ca-certificates/custom-ca-cert.crt:ro"]
        end

        # Copy config.json and CA cert/key into the proxy container
        #
        # @return [void]
        def copy_files
          log(:debug, "Copying proxy config and certs into container '#{container_name}'")
          docker_cp_content(proxy_config.config_json, CONFIG_PATH)
          docker_cp_content(proxy_config.ca_cert, CA_CERT_PATH)
          docker_cp_content(proxy_config.ca_key, CA_KEY_PATH)
        end

        # @param content [String]
        # @param dest_path [String]
        # @return [void]
        def docker_cp_content(content, dest_path)
          Tempfile.create do |tmp|
            tmp.write(content)
            tmp.flush
            run_shell_cmd(["docker", "cp", tmp.path, "#{container_name}:#{dest_path}"], print_output: false)
          end
        end

        # Collect proxy container logs and add to UpdateLogs
        #
        # @return [void]
        def collect_logs
          out, _status = Open3.capture2e("docker", "logs", container_name)
          entries = LogParser.call(out)
          entries.each { |entry| UpdateLogs.fetch.push(entry) }
        rescue StandardError => e
          log(:warn, "Failed to collect proxy logs: #{e.message}")
        end

        # Clean up proxy container and network
        #
        # @return [void]
        def cleanup
          cleanup_step("stop proxy container") do
            run_shell_cmd(["docker", "stop", container_name], print_output: false)
          end
          cleanup_step("remove proxy container") do
            run_shell_cmd(["docker", "rm", "-f", container_name], print_output: false)
          end
          cleanup_step("remove proxy network") do
            run_shell_cmd(["docker", "network", "rm", network_name], print_output: false)
          end
        end

        # Execute a cleanup step, logging but not raising on failure
        #
        # @param description [String]
        # @return [void]
        def cleanup_step(description)
          yield
        rescue StandardError => e
          log(:warn, "Failed to #{description}: #{e.message}")
        end
      end
    end
  end
end
