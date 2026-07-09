# frozen_string_literal: true

class BackgroundMigrationJob < ApplicationJob
  self.good_job_labels = ["background_migrations"]

  queue_as :low

  # Run pending background migrations
  #
  # @return [void]
  def perform
    log(:info, "Running background migrations")
    BackgroundMigration::Runner.call
    log(:info, "Background migrations completed")
  end
end
