# frozen_string_literal: true

module Dependabot
  class MissingConfigurationError < StandardError; end

  module Config
    class Fetcher < ApplicationService
      using Rainbow

      # @param [String] project_name
      # @param [String] branch
      def initialize(project_name, branch: DependabotConfig.config_branch)
        @project_name = project_name
        @branch = branch
      end

      # Dependabot config
      #
      # @return [Configuration]
      def call
        ::Configuration.new(**options)
      end

      private

      attr_reader :project_name

      delegate :config_filename, :config_local_filename, to: DependabotConfig

      # Branch to fetch configuration from
      #
      # @return [String]
      def branch
        @branch ||= gitlab.project(project_name).default_branch
      end

      # Fetch project options
      #
      # Rails cache is used in order to avoid duplicating api calls when in standalone mode both orchestrator and
      # updater container have to fetch configuration from upstream
      #
      # Thread local current is used to preserve options for long running updates that span multiple folders
      #
      # @return [Dependabot::Options::All]
      def options
        return Options::All.new(raw_config, project_name).transform unless AppConfig.standalone?
        return Current.project_options if Current.project_options

        Current.project_options = Rails.cache.fetch("config_opts:#{project_name}", expires_in: 5.minutes) do
          Options::All.new(raw_config, project_name).transform
        end
      end

      # Local dependabot.yml configuration
      #
      # @return [String]
      def local_config
        unless ::File.exist?(config_local_filename)
          raise(MissingConfigurationError, "Local configuration file #{config_local_filename} not found!")
        end

        log(:info, "Found local configuration file #{config_local_filename.bright}")
        ::File.read(config_local_filename)
      end

      # Get dependabot.yml file contents
      #
      # @return [String]
      def raw_config
        log(:info, <<~INFO.strip)
          Fetching configuration file #{config_filename.bright} from branch #{branch.bright} for project #{project_name.bright}
        INFO
        gitlab.file_contents(project_name, config_filename, branch)
      rescue Gitlab::Error::NotFound
        if config_local_filename
          log(:info, "Configuration file #{config_filename.bright} not found, attempting to use local configuration!")
          return local_config
        end

        raise(MissingConfigurationError, "#{config_filename} not present in #{project_name}'s branch #{branch}")
      end
    end
  end
end
