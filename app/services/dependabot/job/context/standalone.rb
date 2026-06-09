# frozen_string_literal: true

module Dependabot
  module Job
    module Context
      class Standalone
        attr_reader :project_name, :package_ecosystem, :directory, :config_name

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
            directory: directory,
            cron: config_entry[:cron]
          )
        end

        # @return [Hash]
        def config_entry
          configuration.entry(name: config_name, package_ecosystem: package_ecosystem, directory: directory)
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
      end
    end
  end
end
