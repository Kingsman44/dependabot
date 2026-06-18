# frozen_string_literal: true

require_relative "boot"

require "rails"
require "action_cable"
require "active_record/railtie"
require "active_model/railtie"
require "active_job/railtie"
require "action_controller/railtie"
require "action_view/railtie"

# Do not require assets group gems in production
Bundler.require(*(Rails.env.production? ? Rails.groups : Rails.groups + %w[assets]))

require_relative "custom_logger"

module DependabotGitlab
  class Application < Rails::Application
    Rainbow.enabled = AppConfig.log_color

    logger = ActiveSupport::TaggedLogging.new(CustomLogger.logger(source: "dependabot"))

    config.load_defaults 8.1
    config.time_zone = "UTC"

    config.active_record.default_timezone = :utc
    config.active_job.queue_adapter = :good_job
    config.solid_cache.expiry_method = :job
    config.solid_cache.expiry_queue = :low

    config.autoload_lib(ignore: %w[tasks task_helpers generators dependabot])

    config.log_level = AppConfig.log_level
    config.logger = logger
    config.lograge.enabled = true
    config.lograge.base_controller_class = ["ActionController::API", "ActionController::Base"]

    Warning.process { |warning| logger.warn(warning.strip) }

    # Set custom log level for ActiveRecord if RAILS_AR_LOG_LEVEL is set
    if ENV["RAILS_AR_LOG_LEVEL"].present?
      config.after_initialize do
        ActiveRecord::Base.logger = CustomLogger.logger(
          source: "active_record",
          log_level: ENV.fetch("RAILS_AR_LOG_LEVEL")
        )
      end
    end
  end
end
