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
      job_ids_to_keep = saved_project_jobs.map(&:id)
      project.update_jobs.where.not(id: job_ids_to_keep).destroy_all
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

      job = Update::Job.find_or_initialize_by(
        name: name,
        project: project,
        package_ecosystem: package_ecosystem,
        directory: directory
      )
      job.cron = opts[:cron]

      # Calculate and set next_run_at for newly created or updated jobs
      calculate_next_run(job) if job.new_record? || job.cron_changed?

      job.save!
      job
    end

    # Calculate and set next_run_at for a job
    # Note: Assumes job.cron is valid (validated at configuration parsing)
    #
    # @param [Update::Job] job
    # @return [void]
    def calculate_next_run(job)
      job.next_run_at = Cron::NextRunCalculator.call(job)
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
