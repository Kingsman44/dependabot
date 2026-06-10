# frozen_string_literal: true

module Dependabot
  module Job
    module Context
      # For standalone mode, directory can be nil if only config_name is provided
      # This allows supporting configs with :directories key
      #
      # In service mode :directories key is always split in to separate jobs
      #
      class Standalone
        attr_reader :project_name, :package_ecosystem, :config_name

        # @param project_name [String]
        # @param package_ecosystem [String]
        # @param directory [String]
        # @param config_name [String, nil]
        def initialize(project_name:, package_ecosystem:, directory:, config_name: nil)
          @project_name = project_name
          @package_ecosystem = package_ecosystem
          @directory = directory
          @config_name = config_name
        end

        # @return [Update::Run, nil]
        def run; end

        # @return [Project]
        def project
          @project ||= Project.new(name: project_name).tap { |record| record.configuration = configuration }
        end

        # @return [Update::Job]
        def update_job
          @update_job ||= ::Update::Job.new(
            project: project,
            name: config_name,
            package_ecosystem: package_ecosystem,
            # non functional in standalone mode but required for model validation
            directory: config_entry[:directory],
            cron: config_entry[:cron]
          )
        end

        # @return [Hash]
        def config_entry
          @config_entry ||= config_entries.first
        end

        # Directory option to set in job json
        #
        # @return [String, nil]
        def directory
          return if directories.present? && directories.size > 1

          config_entry[:directory]
        end

        # All directories that belong to named config option for specific ecosystem
        #
        # @return [Array, nil]
        def directories
          return unless config_name

          @directories ||= config_entries.pluck(:directory).uniq.then do |dirs|
            next if dirs.size <= 1

            dirs
          end
        end

        # @return [Array<Dependabot::Credential>]
        def credentials
          Credentials.call(project.gitlab_access_token, with_secrets: true)
        end

        # @return [Array<Vulnerability>]
        def security_vulnerabilities
          Github::Vulnerabilities::LocalStore.call(package_ecosystem)
        end

        # @return [Array]
        def existing_pull_requests
          []
        end

        # @return [Array]
        def existing_group_pull_requests
          []
        end

        # @return [Array<String>]
        def dependency_names
          []
        end

        # @return [nil]
        def dependency_group_to_refresh; end

        # @return [Boolean]
        def ignore_rules?
          false
        end

        # @return [Boolean]
        def security_updates_only?
          false
        end

        private

        # @return [Configuration]
        def configuration
          @configuration ||= Dependabot::Config::Fetcher.call(project_name)
        end

        def config_entries
          @config_entries ||= configuration.entries(
            **{ name: config_name, package_ecosystem: package_ecosystem, directory: @directory }.compact
          )
        end
      end
    end
  end
end
