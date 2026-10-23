# frozen_string_literal: true

require "securerandom"

module Container
  module Kubernetes
    class Runner < RunnerBase
      # @param proxy_config [Dependabot::Proxy::Config, nil] proxy configuration when credential proxy is enabled
      def initialize(proxy_config: nil, **)
        @proxy_config = proxy_config
        @container_startup_timeout = UpdaterConfig.updater_container_startup_timeout

        super(**)
      end

      def call
        super

        run_updater
        wait_for_completion
      ensure
        collect_proxy_logs
        print_log
        delete_pod
      end

      # Normalize string for kubernetes label value
      #
      # @param [String] str
      #
      # @return [String]
      def self.normalize_label(str)
        ret = str.tr("/", "_").slice(0, 63)

        # label must end with an alphanumeric character
        ret.gsub(/[-_]+$/, "")
      end

      private

      attr_reader :container_startup_timeout, :proxy_config

      # Kubernetes client
      #
      # @return [Kubeclient::Client]
      def client
        @client ||= Client.new
      end

      # Updater pod name
      #
      # @return [String]
      def pod_name
        @pod_name ||= resource_hash.dig(:metadata, :name)
      end

      # Deployment namespace
      #
      # @return [String]
      def namespace
        @namespace ||= resource_hash.dig(:metadata, :namespace)
      end

      # Pod resource definition hash
      #
      # @return [Hash]
      def resource_hash
        @resource_hash ||= {
          metadata: {
            labels: {
              package_ecosystem: package_ecosystem,
              project_name: self.class.normalize_label(project.name)
            }
          }
        }.deep_merge(YAML.safe_load(pod_yml, symbolize_names: true))
      end

      # Pod template yml with placeholders filled
      #
      # @return [String]
      def pod_yml
        @pod_yml ||= format(File.read(UpdaterConfig.updater_template_path), **template_args)
      end

      # Template format arguments
      #
      # @return [Hash]
      def template_args
        args = {
          package_ecosystem: package_ecosystem,
          command: command,
          name_sha: unique_name_postfix
        }.merge(env_template_args)

        return args unless proxy_config

        args.merge(
          proxy_config: encrypt_deterministic(proxy_config.config_json),
          proxy_ca_cert: encrypt_deterministic(proxy_config.ca_cert),
          proxy_image: UpdaterConfig.proxy_image,
          github_access_token_configured: CredentialsConfig.github_access_token.present?.to_s
        )
      end

      # Env var template format arguments
      #
      # @return [Hash]
      def env_template_args
        {
          dependabot_job_token: encrypt_deterministic(run.job_token),
          dependabot_job_id: run.id.to_s,
          dependabot_api_url: internal_api_url,
          dependabot_job_path: DEFAULT_JOB_PATH,
          dependabot_merge_request_timeout: UpdaterConfig.merge_request_timeout.to_s
        }
      end

      # Updater pod template yml with sensitive values removed for safe logging
      #
      # @return [String]
      def sanitized_updater_template
        vars = %w[PROXY_CONFIG PROXY_CA_CERT ENCRYPTED_DEPENDABOT_JOB_TOKEN]
        YAML.dump(resource_hash, stringify_names: true).gsub(
          /(name:\s+(?:#{vars.join('|')})\s*\n\s+value:\s+).*/i,
          '\1"[FILTERED]"'
        )
      end

      # Run updater
      #
      # @return [void]
      def run_updater
        log(:info, "Creating updater pod '#{pod_name}'")
        log(:debug, "Using pod template:\n#{sanitized_updater_template}")
        pod = client.create_pod(Kubeclient::Resource.new(resource_hash))

        log(:info, "Waiting for updater container to start")
        wait_for_startup(pod)
      end

      # Get updater pod
      #
      # @return [Kubeclient::Resource]
      def updater_pod
        client.get_pod(pod_name, namespace)
      end

      # Wait for updater container to start
      #
      # @param [Kubeclient::Resource] pod
      # @return [void]
      def wait_for_startup(pod)
        tries = 1

        while pod.status.phase == "Pending"
          if tries > container_startup_timeout
            raise(TimeoutFailure, "Updater container failed to start within #{container_startup_timeout} seconds.")
          end

          log(:debug, "  updater container is still pending, waiting...")
          tries += 1
          pod = updater_pod
          sleep(1)
        end
        log(:info, "Updater container started successfully")
      end

      # Print updater container log
      #
      # @return [void]
      def print_log
        log(:debug, "Fetching updater container log")
        client.get_pod_log(pod_name, namespace, container: "updater").each_line(&updater_log_processor)
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to fetch updater container log")
      ensure
        flush_updater_multiline_message
      end

      # Collect and parse proxy sidecar logs
      #
      # @return [void]
      def collect_proxy_logs
        return unless proxy_config

        log(:info, "Collecting proxy logs")
        out = client.get_pod_log(pod_name, namespace, container: "proxy")

        Dependabot::Proxy::LogParser.call(out.split("\n")).each do |entry|
          log(UpdaterConfig.print_proxy_logs ? :info : :debug, entry[:message], persist: false)
          add_log_entry(**entry, app_component: "proxy")
        end
      rescue StandardError => e
        log(:warn, "Failed to collect proxy logs: #{e.message}")
      end

      # Wait for pod finish status
      #
      # @return [void]
      def wait_for_completion
        phase = updater_pod.status.phase

        log(:info, "Waiting for updater pod completion")
        while phase == "Running"
          log(:debug, "  pod is still running, waiting...")
          sleep(5)
          phase = updater_pod.status.phase
        end
        return if phase == "Succeeded"

        raise(Failure, <<~ERR)
          Updater pod did not finish successfully.
          Expected pod phase to be 'Succeeded', got: '#{phase}'
        ERR
      end

      # Delete updater pod
      #
      # @return [void]
      def delete_pod
        unless UpdaterConfig.delete_updater_container?
          log(:info, "Skipping updater pod deletion due to container delete option set to 'false'")
          return
        end

        log(:info, "Deleting pod '#{pod_name}'")
        client.delete_pod(pod_name, namespace)
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to delete updater pod '#{pod_name}'")
      end
    end
  end
end
