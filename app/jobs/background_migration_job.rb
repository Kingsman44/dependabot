# frozen_string_literal: true

class BackgroundMigrationJob < ApplicationJob
  queue_as :low

  # Run background migration
  #
  # @return [void]
  def perform
    run_within_context({ job: "background-migrations" }) do
      log(:info, "Running background migrations")

      # ActiveRecord migrations are run via rails db:migrate
      # This job can be used for data migrations if needed
    end
  end
end
