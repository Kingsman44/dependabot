# frozen_string_literal: true

class PostUpdateHooksJob < ApplicationJob
  self.good_job_labels = ["post_update_hooks"]

  SERVICES = [
    Updater::PostUpdate::VulnerabilityIssueCreation,
    Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup,
    Updater::PostUpdate::ObsoleteMrCleanup
  ].freeze

  queue_as :default

  # @param run_id [Integer]
  # @return [void]
  def perform(run_id)
    run = Update::Run.find(run_id)

    SERVICES.each { |service| call_service(service, run) }
  end

  private

  # @param service [Class]
  # @param run [Update::Run]
  # @return [void]
  def call_service(service, run)
    service.call(run: run)
  rescue StandardError => e
    log_error(e, message_prefix: "Post-update hook #{service.name} failed")
  end
end
