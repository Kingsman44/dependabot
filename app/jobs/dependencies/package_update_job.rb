# frozen_string_literal: true

module Dependencies
  class PackageUpdateJob < ApplicationJob
    self.good_job_labels = ["notify_release"]

    using Rainbow

    queue_as :low

    # Trigger package updates
    #
    # @param [String] name
    # @param [String] package_ecosystem
    # @param [String] project_name
    # @param [String, nil] directory
    # @param [Boolean] ignore_rules
    # @return [void]
    def perform(dependency_name:, package_ecosystem:, project_name: nil, directory: nil, ignore_rules: false)
      @dependency_name = dependency_name
      @package_ecosystem = package_ecosystem
      @project_name = project_name
      @directory = directory
      @ignore_rules = ignore_rules

      log(:info, "Triggering updates for #{package_ecosystem.bright}, package #{dependency_name.bright}")
      update_jobs.each { |update_job| enqueue_update(update_job) }
    end

    private

    attr_reader :dependency_name, :package_ecosystem, :project_name, :directory, :ignore_rules

    # @return [ActiveRecord::Relation<Update::Job>, Array<Update::Job>]
    def update_jobs
      jobs = project_name.blank? ? Update::Job.all : Project.find_by!(name: project_name).update_jobs
      jobs = jobs.where(package_ecosystem: package_ecosystem)
      return jobs if directory.blank?

      jobs.select { |job| Dependabot::DirectoryScope.new(job.directories).covers?([directory]) }
    end

    # @param update_job [Update::Job]
    # @return [void]
    def enqueue_update(update_job)
      UpdateRunnerJob.perform_later(update_job.id, dependency_names: [dependency_name], ignore_rules: ignore_rules)
    end
  end
end
