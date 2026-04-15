# frozen_string_literal: true

Rails.application.configure do
  # Faster boot for rake tasks
  config.cache_classes = false
  config.eager_load = true

  # Disable web server features
  config.public_file_server.enabled = false
  config.force_ssl = false
  config.assume_ssl = false
  config.action_controller.perform_caching = false
  config.silence_healthcheck_path = nil

  # No background job processing
  config.active_job.queue_adapter = :inline

  config.cache_store = :file_store, AppConfig.standalone_cache_path
end
