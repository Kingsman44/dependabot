# frozen_string_literal: true

module Dependabot
  module Config
    class MissingConfigurationError < StandardError; end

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
        ::Configuration.new(**Options::All.new(raw_config, project_name).transform)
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

      # Local dependabot.yml configuration
      #
      # @return [String]
      def local_config
        return unless config_local_filename && ::File.exist?(config_local_filename)

        log(:debug, "Using local '#{config_local_filename}' configuration")
        ::File.read(config_local_filename)
      end

      # Get dependabot.yml file contents
      #
      # @return [String]
      def raw_config
        log(:info, "Fetching configuration for #{project_name.bright} from #{branch.bright}")
        gitlab.file_contents(project_name, config_filename, branch)
      rescue Gitlab::Error::NotFound
        log(:debug, "Configuration '#{config_filename}' not found!")
        return local_config if local_config

        raise(MissingConfigurationError, "#{config_filename} not present in #{project_name}'s branch #{branch}")
      end
    end
  end
end
