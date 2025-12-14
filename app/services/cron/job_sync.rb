# frozen_string_literal: true

module Cron
  class JobSync < ApplicationService
    # @param [Project] project
    def initialize(project)
      @project = project
    end

    # Sync jobs and return array
    #
    # @return [Array<Update::Job>]
    def call
      return unless config

      sync_jobs
      saved_project_jobs
    end

    private

    # @return [Project]
    attr_reader :project

    # Dependabot configuration
    #
    # @return [Configuration]
    def config
      @config ||= project.configuration
    end

    # Destroy jobs not present in config anymore
    #
    # @return [void]
    def sync_jobs
      removed_jobs = project.update_jobs.where.not(
        saved_project_jobs.map { |job| { package_ecosystem: job.package_ecosystem, directory: job.directory } }
          .reduce(:or)
      )

      removed_jobs.destroy_all if removed_jobs.any?
    end

    # Persist project jobs
    #
    # @return [Array<Update::Job>]
    def saved_project_jobs
      @saved_project_jobs ||= config.updates.map { |opts| save_project_job(opts) }
    end

    # Persist project dependency update job
    #
    # @param [Hash] opts
    # @return [Update::Job]
    def save_project_job(opts)
      package_ecosystem = opts[:package_ecosystem]
      directory = opts[:directory]
      name = cron_job_name(package_ecosystem, directory)

      # TODO: With Solid Queue, recurring tasks will be configured via config/recurring.yml
      # For now, we just persist the Update::Job record

      Update::Job.find_or_create_by!(
        name: name,
        project: project,
        package_ecosystem: package_ecosystem,
        directory: directory
      ).tap do |job|
        job.cron = opts[:cron]
        job.save!
      end
    end

    # Cron job name
    #
    # @param [String] package_ecosystem
    # @param [String] directory
    # @return [String]
    def cron_job_name(package_ecosystem, directory)
      "#{project.name}:#{package_ecosystem}:#{directory}"
    end
  end
end
