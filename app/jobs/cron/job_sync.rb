# frozen_string_literal: true

module Cron
  class JobSync < ApplicationJob
    queue_as :low

    # Sync cron jobs and return array
    #
    # @param [String] project_name
    # @return [Array<Update::Job>]
    def perform(project_name)
      @project_name = project_name
      return unless config

      sync_jobs
      saved_project_jobs
    end

    private

    # @return [String]
    attr_reader :project_name

    def project
      @project ||= Project.find_by(name: project_name)
    end

    # Dependabot configuration
    #
    # @return [Config]
    def config
      @config ||= project.configuration
    end

    # Destroy jobs not present in config anymore
    #
    # @return [void]
    def sync_jobs
      removed_jobs = project.update_jobs.where(
        "$nor" => saved_project_jobs.map do |job|
                    { package_ecosystem: job.package_ecosystem, directory: job.directory }
                  end
      )

      removed_jobs.each { |job| Sidekiq::Cron::Job.destroy(cron_job_name(job.package_ecosystem, job.directory)) }
      removed_jobs.destroy
    end

    # Persist project jobs
    #
    # @return [Update::Job]
    def saved_project_jobs
      @saved_project_jobs ||= config.updates.map { |opts| save_project_job(opts) }
    end

    # Persist project dependency update job
    #
    # @param [Hash] opts
    # @return [ProjectJob]
    def save_project_job(opts)
      package_ecosystem = opts[:package_ecosystem]
      directory = opts[:directory]
      name = cron_job_name(package_ecosystem, directory)

      Sidekiq::Cron::Job.new(
        name: name,
        cron: opts[:cron],
        class: UpdateRunnerJob.to_s,
        args: { "project_name" => project.name, "package_ecosystem" => package_ecosystem, "directory" => directory },
        active_job: true,
        description: "Update #{package_ecosystem} dependencies for #{project.name} in #{directory}"
      ).save

      Update::Job.find_or_create_by(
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
