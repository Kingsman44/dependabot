# frozen_string_literal: true

module Standalone
  module Setup
    class JobCreator < ApplicationService
      def initialize(project_name:, package_ecosystem:, directory:, config_name:)
        @project_name = project_name
        @package_ecosystem = package_ecosystem
        @directory = directory
        @config_name = config_name
      end

      def call
        validate_args!

        project.update_jobs.create!(
          name: config_entry[:name],
          package_ecosystem: package_ecosystem,
          directory: directories.first || "/",
          cron: "1 * * * *"
        )
      end

      private

      attr_reader :project_name, :package_ecosystem, :directory, :config_name

      # @return [Configuration]
      delegate :configuration, to: :project

      def validate_args!
        raise("Either directory or config_name is required") if directory.blank? && config_name.blank?
      end

      # @return [Project]
      def project
        @project ||= Project.create!(name: project_name).tap do |record|
          config = Dependabot::Config::Fetcher.call(project_name)
          record.create_configuration!(updates: config.updates, registries: config.registries.registries)
        end
      end

      # @return [Hash]
      def config_filter
        @config_filter ||= {
          name: config_name,
          package_ecosystem: package_ecosystem,
          directory: directory
        }.compact_blank
      end

      # @return [Array<Hash>]
      def config_entries
        @config_entries ||= configuration.entries(**config_filter)
      end

      # @return [Hash]
      def config_entry
        @config_entry ||= config_entries.first || raise("No standalone configuration entry matched #{config_filter}")
      end

      # @return [Array<String>]
      def directories
        @directories ||= config_entries.pluck(:directory).uniq
      end
    end
  end
end
