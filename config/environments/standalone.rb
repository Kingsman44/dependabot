# frozen_string_literal: true

require_relative "production"
Rails.application.configure do
  # Faster boot for rake tasks
  config.eager_load = false
  config.cache_classes = false

  # Disable web server features
  config.public_file_server.enabled = false
  config.force_ssl = false
  config.assume_ssl = false
  config.action_controller.perform_caching = false
  config.silence_healthcheck_path = nil

  # No background job processing
  config.active_job.queue_adapter = :inline

  # Simple caching
  config.cache_store = :memory_store
end
