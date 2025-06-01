# frozen_string_literal: true

module Cron
  class JobRemover < ApplicationJob
    queue_as :low

    # Destroy all project related jobs
    #
    # @return [void]
    def perform(project_name)
      log(:info, "Removing all dependency update jobs for project: #{project_name}")
      cron_jobs(project_name).each(&:destroy)
    end

    private

    attr_reader :project_name

    # Sidekiq cron jobs
    #
    # @param [String] project_name
    # @return [Array<Sidekiq::Cron::Job>]
    def cron_jobs(project_name)
      Sidekiq::Cron::Job.all.select { |job| job.name.match?(/^#{project_name}:.*/) }
    end
  end
end
