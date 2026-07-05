# frozen_string_literal: true

module Standalone
  class RunPreparer < ApplicationService
    def initialize(project_name:, package_ecosystem:, directory:, config_name:, id:, dependency_names:)
      @project_name = project_name
      @package_ecosystem = package_ecosystem
      @directory = directory
      @config_name = config_name
      @id = id
      @dependency_names = dependency_names
    end

    # @return [Update::Run]
    def call
      ActiveRecord::Base.transaction { create_run! }
    end

    private

    attr_reader :project_name, :package_ecosystem, :directory, :config_name, :id, :dependency_names

    # @return [Update::Run]
    def create_run!
      raise("Either directory or config_name is required") if directory.blank? && config_name.blank?

      update_job.runs.create!(
        id: id,
        name: Update::Run::VERSION_UPDATE,
        status: Update::Run::RUNNING,
        job_token: job_token,
        dependency_names: dependency_names,
        ignore_rules: false,
        security_updates_only: StandaloneConfig.security_updates_only
      )
    end

    # @return [String]
    def job_token
      @job_token ||= ENV.fetch("DEPENDABOT_JOB_TOKEN") do
        EncryptHelper.decrypt_deterministic(ENV.fetch("ENCRYPTED_DEPENDABOT_JOB_TOKEN"))
      end
    end

    # @return [Update::Job]
    def update_job
      project.update_jobs.create!(
        name: config_entry[:name],
        package_ecosystem: package_ecosystem,
        directory: directories.first || "/",
        cron: "1 * * * *"
      )
    end

    # @return [Project]
    def project
      @project ||= Project.create!(name: project_name).tap do |record|
        record.create_configuration!(updates: configuration.updates, registries: configuration.registries.registries)
      end
    end

    # @return [Configuration]
    def configuration
      @configuration ||= Dependabot::Config::Fetcher.call(project_name)
    end

    # @return [Hash]
    def config_entry
      @config_entry ||= config_entries.first || raise("No standalone configuration entry matched #{selection.inspect}")
    end

    # @return [Array<String>]
    def directories
      @directories ||= config_entries.pluck(:directory).uniq
    end

    # @return [Array<Hash>]
    def config_entries
      @config_entries ||= configuration.entries(**selection)
    end

    # @return [Hash]
    def selection
      { name: config_name, package_ecosystem: package_ecosystem, directory: directory }.compact_blank
    end
  end
end
