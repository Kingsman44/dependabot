# frozen_string_literal: true

class BackgroundMigrationJob < ApplicationJob
  self.good_job_labels = ["background_migrations"]

  queue_as :low

  # Run pending background migrations
  #
  # @return [void]
  def perform
    run_within_context({ job: "background-migrations" }) do
      log(:info, "Running background migrations")
      BackgroundMigration::Runner.call
      log(:info, "Background migrations completed")
    end
  end
end
