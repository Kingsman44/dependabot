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
      directories = Dependabot::DirectoryScope.from_config(opts).to_a
      job = matching_job(opts, directories) || project.update_jobs.new
      job.assign_attributes(
        package_ecosystem: opts[:package_ecosystem],
        directories: directories,
        name: opts[:name],
        cron: opts[:cron]
      )
      job.save!
      job
    end

    # @param [Hash] opts
    # @param [Array<String>] directories
    # @return [Update::Job, nil]
    def matching_job(opts, directories)
      project.update_jobs.where(package_ecosystem: opts[:package_ecosystem], name: opts[:name]).find do |job|
        Dependabot::DirectoryScope.new(job.directories).same?(directories)
      end
    end
  end
end
