# frozen_string_literal: true

require "open3"

module Support
  module E2E
    class Deployer
      def initialize
        @logger = Logger.new($stdout)
        @compose_project = ENV["COMPOSE_PROJECT_NAME"] || "dependabot"
        @mock_image = ENV["MOCK_IMAGE"] || "thiht/smocker:0.18.2"
      end

      def self.call
        new.call
      end

      def call
        log("Deploying instance of app using #{base_image ? "'#{base_image}'" : 'default'} image")
        pull_app_images
        deploy_app
      end

      private

      attr_reader :logger, :compose_project, :mock_image

      # Environment variables for compose deployment
      #
      # @return [Hash]
      def env
        @env ||= {
          "BASE_IMAGE" => base_image,
          "UPDATER_IMAGE_PATTERN" => image_name ? "#{image_name}-%<package_ecosystem>s:#{image_tag}" : nil,
          "SETTINGS__GITLAB_URL" => "http://gitlab:8080",
          "SETTINGS__DEPENDABOT_URL" => "http://ci-test.com",
          "SETTINGS__GITLAB_ACCESS_TOKEN" => "e2e-test",
          "SETTINGS__GITHUB_ACCESS_TOKEN" => ENV["GITHUB_ACCESS_TOKEN_TEST"],
          "SETTINGS__LOG_COLOR" => "true",
          "REDIS_EXTRA_FLAGS" => "--protected-mode no"
        }.compact
      end

      # App image name
      #
      # @return [String]
      def image_name
        @image_name ||= ENV["APP_IMAGE_NAME"]
      end

      # App image tag
      #
      # @return [String]
      def image_tag
        @image_tag ||= ENV["CURRENT_TAG"] || "latest"
      end

      # Base image
      #
      # @return [String]
      def base_image
        @base_image ||= image_name ? "#{image_name}:#{image_tag}" : nil
      end

      # Compose yml with additional gitlab mock service
      #
      # @return [String]
      def compose_yml
        @compose_yml ||= YAML.load_file("docker-compose.yml", aliases: true).then do |compose_hash|
          compose_hash["services"]["gitlab"] = {
            "image" => mock_image,
            "ports" => ["8081:8081"]
          }

          compose_hash.to_yaml
        end
      end

      # Compose base command
      #
      # @return [Array]
      def compose_cmd_base
        @compose_cmd_base ||= ["docker", "compose", "-f", "-", "--project-name", compose_project]
      end

      # Pull app images
      #
      # @return [void]
      def pull_app_images
        log("Pulling app images")
        run_compose_cmd("pull", "--quiet", "--include-deps")
      end

      # Deploy app
      #
      # @return [void]
      def deploy_app
        log("Deploying app")
        run_compose_cmd("up", "--wait")
      end

      # Run shell command
      #
      # @param [Array] cmd
      # @return [void]
      def run_compose_cmd(*cmd)
        Open3.popen3(env, *compose_cmd_base, *cmd) do |stdin, _out, err, wait_thr|
          stdin.write(compose_yml)
          stdin.close
          next if wait_thr.value.success?

          raise(
            "Command failed: '#{cmd.join(' ')}'.\nExit code: #{wait_thr.value.exitstatus}.\nErr output:\n #{err.read}"
          )
        end
      end

      # Log message
      #
      # @param [String] message
      # @return [void]
      def log(message)
        logger.info(message)
      end
    end
  end
end
