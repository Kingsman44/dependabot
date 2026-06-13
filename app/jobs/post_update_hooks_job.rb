# frozen_string_literal: true

class PostUpdateHooksJob < ApplicationJob
  self.good_job_labels = ["post_update_hooks"]

  SERVICES = [
    Updater::PostUpdate::VulnerabilityIssueCreation,
    Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup,
    Updater::PostUpdate::ObsoleteMrCleanup
  ].freeze

  queue_as :default

  # @param [GoodJob::Batch] batch
  # @param [Hash] context
  # @return [void]
  def perform(batch, context)
    return unless callback_event(context) == :finish

    @batch = batch
    SERVICES.each { |service| call_service(service) }
  end

  private

  attr_reader :batch

  # @param context [Hash]
  # @return [Symbol]
  def callback_event(context)
    (context[:event] || context["event"]).to_sym
  end

  # @param service [Class]
  # @return [void]
  def call_service(service)
    service.call(update_job: update_job)
  rescue StandardError => e
    log_error(e, message_prefix: "Post-update hook #{service.name} failed")
  end

  # @return [Update::Job]
  def update_job
    @update_job ||= Update::Job.find(batch.properties.fetch("update_job_id"))
  end
end
