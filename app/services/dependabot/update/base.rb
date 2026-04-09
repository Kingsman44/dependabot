# frozen_string_literal: true

module Dependabot
  module Update
    # Base class for dependency updater implementations
    #
    class Base < ApplicationService # rubocop:disable Metrics/ClassLength
      using Rainbow

      class << self
        def call(**kwargs)
          RequestStore[:update_run_id] = kwargs[:run_id]
          set_environment!(kwargs[:run_id], kwargs[:project_name])

          new(**kwargs.except(:run_id)).call
        ensure
          reset_environment!
        end

        # Repo contents path
        #
        # @param [String] project_name
        # @return [String]
        def repo_path(project_name)
          Rails.root.join("tmp", "repo-contents", project_name).to_s
        end

        private

        # Add dependabot-core related environment variables and global settings
        #
        # @param [Integer, nil] run_id
        # @param [String] project_name
        # @return [void]
        def set_environment!(run_id, project_name)
          # for standalone mode or ad hoc single dependency update or mr recreate jobs, no internal run_id is created
          # for dependabot-core to work, a random uniq id needs to be generated
          ENV["DEPENDABOT_JOB_ID"] = (run_id.presence || SecureRandom.uuid).to_s
          ENV["DEPENDABOT_REPO_CONTENTS_PATH"] = repo_path(project_name)
          RequestStore[:repo_contents_path] = repo_path(project_name)

          Experiments.register(:enable_beta_ecosystems, true)
        end

        # Reset dependabot related environment variables
        #
        # @return [void]
        def reset_environment!
          ENV["DEPENDABOT_JOB_ID"] = nil
          ENV["DEPENDABOT_REPO_CONTENTS_PATH"] = nil
          ENV["DEPENDABOT_JOB_PATH"] = nil
          RequestStore[:repo_contents_path] = nil

          Experiments.reset!
        end
      end

      def initialize(project_name:, ignore_rules: false, dependency_name: nil)
        @project_name = project_name
        @ignore_rules = ignore_rules
        @dependency_name = dependency_name
        @repo_contents_path = self.class.repo_path(project_name)
      end

      private

      attr_reader :project_name, :ignore_rules, :dependency_name, :repo_contents_path

      # :nocov:

      # Project
      #
      # @return [Project]
      def project
        raise("Implement #{self.class}#project")
      end

      # Project configuration
      #
      # @return [Configuration]
      def project_configuration
        raise("Implement #{self.class}#project_configuration")
      end

      # Specific update configuration entry
      #
      # @return [Hash]
      def config_entry
        raise("Implement #{self.class}#config_entry")
      end

      # Gitlab project
      #
      # @return [Gitlab::ObjectifiedHash]
      def gitlab_project
        @gitlab_project ||= gitlab.project(project_name)
      end
      alias_method :fetch_gitlab_project, :gitlab_project

      # Directories with parsed dependencies and dependency files
      #
      # @return [Array<Hash>]
      def directories
        @directories ||= Semaphore.synchronize do
          Files::Parser.call(
            multi_dir_file_fetcher: fetcher,
            repo_contents_path: repo_contents_path,
            config_entry: config_entry,
            credentials: credentials,
            dependency_name: dependency_name
          )
        end
      end

      # Update dependency and return updated dependency container
      #
      # @param [Dependabot::Dependency] dependency
      # @param [Array<Dependabot::DependencyFile>] files
      # @return [Dependabot::UpdatedDependency]
      def update_dependency(dependency, files)
        Update::Checker.call(
          dependency: dependency,
          dependency_files: files,
          config_entry: config_entry,
          repo_contents_path: repo_contents_path,
          credentials: credentials,
          ignore_rules: ignore_rules
        )
      end

      # Get file fetcher
      #
      # @return [Dependabot::MultiDirFileFetcher]
      def fetcher
        return @fetcher if @fetcher

        # ensure job.json file is created before fetching files
        create_job_json

        @fetcher = Files::Fetcher.call(
          project_name: project_name,
          config_entry: config_entry,
          credentials: credentials,
          repo_contents_path: repo_contents_path
        )
      end

      # Combined credentials
      #
      # @return [Array<Dependabot::Credential>]
      def credentials
        @credentials ||= [
          *Credentials.call(project.gitlab_access_token, with_secrets: include_secrets?),
          *registries
        ]
      end

      # Allowed private registries
      #
      # @return [Array<Hash>]
      def registries
        @registries ||= project_configuration.allowed_registries(
          config_entry[:registries],
          with_secrets: include_secrets?
        )
      end

      # Whether to include secrets in credentials.
      # When credential proxy is enabled, secrets are injected by the proxy.
      #
      # @return [Boolean]
      def include_secrets?
        !UpdaterConfig.credential_proxy_enabled?
      end

      # Dependency groups
      #
      # @return [Array<Dependabot::DependencyGroup>]
      def dependency_groups
        @dependency_groups ||= config_entry[:groups]&.map do |name, rules|
          Dependabot::DependencyGroup.new(name: name, rules: rules)
        end
      end

      # Create job.json file for dependabot ecosystem
      #
      # @return [void]
      def create_job_json
        ENV["DEPENDABOT_JOB_PATH"] ||= JobJsonCreator.call(
          project_name: project_name,
          default_branch: gitlab_project.default_branch,
          config_entry: config_entry
        )
      end
    end
  end
end
