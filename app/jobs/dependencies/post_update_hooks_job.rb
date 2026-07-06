# frozen_string_literal: true

module Dependencies
  class PostUpdateHooksJob < ApplicationJob
    self.good_job_labels = ["post_update_hooks"]

    SERVICES = [
      Update::PostUpdate::VulnerabilityIssueCreation,
      Update::PostUpdate::ObsoleteVulnerabilityIssueCleanup,
      Update::PostUpdate::ObsoleteMrCleanup
    ].freeze

    queue_as :default

    # @param [GoodJob::Batch] batch
    # @param [Hash] context
    # @return [void]
    def perform(batch, context)
      return unless context[:event] == :finish

      update_job = Update::Job.find(batch.properties.fetch(:update_job_id))
      log(:info, "Starting post-update hooks for update job #{update_job.id}")
      SERVICES.each { |service| call_service(service, update_job) }
    end

    private

    attr_reader :batch

    # @param service [Class]
    # @param update_job [Update::Job]
    # @return [void]
    def call_service(service, update_job)
      service.call(update_job: update_job)
    rescue StandardError => e
      log_error(e, message_prefix: "Post-update hook #{service.name} failed")
    end
  end
end
