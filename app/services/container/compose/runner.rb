# frozen_string_literal: true

require "yaml"

module Container
  module Compose
    class Runner < RunnerBase
      prepend Proxy if UpdaterConfig.credential_proxy_enabled?

      SSL_CERT_FILE_VAR_NAME = "SSL_CERT_FILE"

      def call
        super

        log(:info, "Creating updater container using image '#{updater_image}'")
        pull_images
        run_update
      ensure
        run_teardown!
      end

      private

      # Raw compose yml
      #
      # @return [Hash]
      def compose_yml
        @compose_yml ||= YAML.load_file(UpdaterConfig.updater_template_path, aliases: true)
      end

      # Full compose configuration with updater service
      #
      # @return [String]
      def compose_conf
        @compose_conf ||= { "services" => { "updater" => updater_service } }.to_yaml
      end

      # Updater service configuration
      #
      # @return [Hash]
      def updater_service
        compose_yml["x-updater"].then do |conf|
          env = conf["environment"]
                .except(SSL_CERT_FILE_VAR_NAME)
                .merge({ "SETTINGS__METRICS" => "false", "RAILS_ENV" => Rails.env.to_s, **cert_env_vars })

          { "image" => updater_image, **conf.merge("environment" => env) }
        end
      end

      # Cert related variables
      #
      # @return [Hash]
      def cert_env_vars
        return {} unless encoded_custom_cert

        { "CUSTOM_CA_CERT" => encoded_custom_cert }
      end

      # Updater docker image
      #
      # @return [String]
      def updater_image
        @updater_image ||= format(UpdaterConfig.updater_image_pattern, package_ecosystem: package_ecosystem)
      end

      # Base64-encoded custom SSL cert for updater container
      #
      # @return [String, nil]
      def encoded_custom_cert
        return @encoded_custom_cert if defined?(@encoded_custom_cert)

        cert_file = ENV[SSL_CERT_FILE_VAR_NAME]
        return @encoded_custom_cert = nil unless cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)

        @encoded_custom_cert = Base64.strict_encode64(File.read(cert_file))
      end

      # Compose run command
      #
      # @return [Array]
      def compose_run_cmd
        [
          "docker", "compose", "-f", "-", "run", "--no-TTY", "--quiet-pull",
          "--name", "updater-#{package_ecosystem}-#{unique_name_postfix}",
          "updater", "bundle", "exec", "rake", rake_task
        ]
      end

      # Force pull updater image
      #
      # @return [void]
      def pull_images
        return unless UpdaterConfig.compose_updater_always_pull?

        log(:info, "Pulling updater image")
        run_shell_cmd(["docker", "pull", "--quiet", updater_image], print_output: false)
      end

      # Run dependency update
      #
      # @return [void]
      def run_update
        log(:debug, "Using following configuration for updater container:\n#{sanitized_compose_conf}")
        run_shell_cmd(compose_run_cmd, stdin_data: compose_conf)
      end

      # Remove updater container after run completes
      #
      # @return [void]
      def run_teardown!
        compose_rm
      end

      # @return [void]
      def compose_rm
        return unless UpdaterConfig.delete_updater_container?

        log(:info, "Removing updater container")
        run_shell_cmd(["docker", "compose", "-f", "-", "rm"], stdin_data: compose_conf)
      rescue StandardError => e
        log(:warn, "Failed to remove updater container: #{e.message}")
      end

      # Remove sensitive fields when logging complete compose config
      #
      # @return [String]
      def sanitized_compose_conf
        compose_conf.gsub(/(CUSTOM_CA_CERT|PROXY_CA_CERT|PROXY_CONFIG)(: ?)\S+/i, '\1\2[FILTERED]')
      end
    end
  end
end
