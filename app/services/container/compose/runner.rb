# frozen_string_literal: true

require "yaml"
require "open3"

module Container
  module Compose
    class Runner < RunnerBase
      # @param deny_vars [Array<String>, nil] env var names to strip from compose environment
      # @param extra_vars [Hash, nil] env vars to inject into compose environment
      def initialize(deny_vars: [], extra_vars: nil, **rest)
        super(**rest)

        @deny_vars = [*deny_vars, "SSL_CERT_FILE"]
        @extra_vars = extra_vars
      end

      def call
        super

        log(:info, "Creating updater container using image '#{updater_image}'")
        pull_updater_image
        run_update
      end

      private

      attr_reader :deny_vars, :extra_vars

      # Raw compose yml
      #
      # @return [Hash]
      def compose_yml
        @compose_yml ||= YAML.load_file(UpdaterConfig.updater_template_path, aliases: true)
      end

      # Updater container configuration
      #
      # @return [Hash]
      def updater_conf
        @updater_conf ||= {
          "services" => {
            "updater" => {
              "image" => updater_image,
              **compose_yml["x-updater"].then do |conf|
                extra_env = { "SETTINGS__METRICS" => "false" }
                filtered_env = conf["environment"].except(*deny_vars)
                extra_env["CUSTOM_CA_CERT"] = custom_cert_file if custom_cert_file
                extra_env.merge!(extra_vars) if extra_vars

                conf.merge("environment" => { **filtered_env, **extra_env })
              end
            }
          }
        }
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
        cmd_base << "--rm" if UpdaterConfig.delete_updater_container?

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
        log(:debug, "Using following configuration for updater container:\n#{updater_conf.to_yaml}")
        run_shell_cmd(compose_run_cmd, stdin_data: updater_conf.to_yaml)
      end

      # Custom ssl cert file
      #
      # @return [String]
      def custom_cert_file
        return @custom_cert_encoded if defined?(@custom_cert_encoded)
        return @custom_cert_encoded = nil unless valid_custom_cert?

        @custom_cert_file = Base64.strict_encode64(File.read(ENV["SSL_CERT_FILE"]))
      end

      # Valid custom ssl cert file present
      #
      # @return [Boolean]
      def valid_custom_cert?
        cert_file = ENV["SSL_CERT_FILE"]

        cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)
      end
    end
  end
end
