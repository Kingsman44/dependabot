# frozen_string_literal: true

require "yaml"

module Container
  module Compose
    class Runner < RunnerBase
      prepend Proxy if UpdaterConfig.credential_proxy_enabled?

      def initialize(secret_env_vars: [], **args)
        @secret_env_vars = secret_env_vars

        super(**args)
      end

      def call
        super

        log(:debug, "Using following configuration for updater container:\n#{sanitized_compose_conf}")
        run_update
      rescue Container::Failure => e
        log(:error, "Updater container execution failed: #{e.message}")
        raise
      ensure
        run_teardown!
      end

      private

      attr_reader :secret_env_vars

      delegate :updater_image_pattern,
               :delete_updater_container?,
               :compose_updater_always_pull?,
               :credential_proxy_enabled?,
               :print_proxy_logs,
               to: UpdaterConfig

      # Raw compose yml
      #
      # @return [Hash]
      def compose_yml
        @compose_yml ||= YAML.load_file(UpdaterConfig.updater_template_path, aliases: true)
      end

      # Full compose configuration with required services
      #
      # @return [String]
      def compose_conf
        @compose_conf ||= { "services" => services }.to_yaml
      end

      # Command base
      #
      # @return [Array]
      def cmd_base
        @cmd_base ||= [
          "docker", "compose", "-f", "-",
          "--progress", "plain",
          "--project-name", "updater-#{package_ecosystem}-#{unique_name_postfix}"
        ]
      end

      # Compose services for service mode updater execution
      #
      # @return [Hash]
      def services
        { "updater" => updater_service }
      end

      # Updater service config
      #
      # @return [Hash]
      def updater_service
        {
          "image" => updater_image,
          "depends_on" => updater_service_dependencies,
          **compose_yml["x-updater"].merge("environment" => updater_env)
        }.compact
      end

      # Updater service dependencies
      #
      # @return [Hash]
      def updater_service_dependencies
        return unless credential_proxy_enabled?

        { "proxy" => { "condition" => "service_healthy" } }
      end

      # Updater container environment
      #
      # @return [Hash]
      def updater_env
        compose_yml["x-updater"]["environment"]
          .except(CertWrapper::SSL_CERT_FILE_VAR_NAME)
          .merge({ "SETTINGS__METRICS" => "false", "RAILS_ENV" => Rails.env.to_s, **cert_env_vars, **env_vars })
      end

      # Updater environment variables
      #
      # @return [Hash]
      def env_vars
        {
          "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => encrypt_deterministic(run.job_token),
          "DEPENDABOT_JOB_ID" => run.id.to_s,
          "DEPENDABOT_API_URL" => internal_api_url,
          "DEPENDABOT_JOB_PATH" => DEFAULT_JOB_PATH,
          "DEPENDABOT_PULL_REQUEST_TIMEOUT" => UpdaterConfig.merge_request_timeout.to_s
        }.compact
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
        @updater_image ||= format(updater_image_pattern, package_ecosystem: package_ecosystem)
      end

      # Base64-encoded custom SSL cert for updater container
      #
      # @return [String, nil]
      def encoded_custom_cert
        return @encoded_custom_cert if defined?(@encoded_custom_cert)

        cert_file = ENV[CertWrapper::SSL_CERT_FILE_VAR_NAME]
        return @encoded_custom_cert = nil unless cert_file.present? && File.file?(cert_file) && !File.empty?(cert_file)

        @encoded_custom_cert = base_encode(File.read(cert_file))
      end

      # Run dependency update
      #
      # @return [void]
      def run_update
        msg = "Starting updater container using image '#{updater_image}'"
        msg = "#{msg} with credential proxy sidecar '#{UpdaterConfig.proxy_image}'" if credential_proxy_enabled?
        log(:info, msg)

        cmd = [*cmd_base, "run", "--no-TTY", "--quiet-pull"]
        cmd.push("--rm") if delete_updater_container?
        cmd.push("--pull", "always") if compose_updater_always_pull? && !credential_proxy_enabled?
        run_shell_cmd([*cmd, "updater", command], stdin_data: compose_conf, output_processor: updater_log_processor)
      ensure
        flush_updater_multiline_message
      end

      # Remove updater container after run completes
      #
      # @return [void]
      def run_teardown!
        compose_down
      end

      # @return [void]
      def compose_down
        return unless delete_updater_container?

        log(:info, "Cleaning up updater environment")
        run_shell_cmd([*cmd_base, "down"], stdin_data: compose_conf)
      rescue StandardError => e
        log(:warn, "Failed to clean up updater environment: #{e.message}")
      end

      # Updater config yml with sensitive values removed for safe logging
      #
      # @return [String]
      def sanitized_compose_conf
        secret_vars = [
          "CUSTOM_CA_CERT",
          "PROXY_CA_CERT",
          "PROXY_CONFIG",
          "SENTRY_DSN",
          "SECRET_KEY_BASE",
          "DB_PASSWORD",
          "ENCRYPTED_DEPENDABOT_JOB_TOKEN",
          *secret_env_vars
        ]
        compose_conf.gsub(/(#{secret_vars.join('|')})(: ?)\S+/i, '\1\2[FILTERED]')
      end
    end
  end
end
