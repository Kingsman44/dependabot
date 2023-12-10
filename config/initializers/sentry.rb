# frozen_string_literal: true

# Load stackprof if sentry profiling is enabled
if [AppConfig.sentry_traces_sample_rate, AppConfig.sentry_profiles_sample_rate].all? { |rate| rate == 1 }
  require "stackprof"
end

require "sentry-ruby"
require "sentry-rails"
require "sentry-sidekiq"

# rubocop:disable Metrics/BlockLength
Sentry.init do |config|
  logger = CustomLogger.logger(source: "sentry", logdev: :file)

  config.enabled_environments = ["production"]
  config.release = "dependabot-gitlab@#{ENV['APP_VERSION']}"
  config.skip_rake_integration = true
  config.logger = logger
  config.traces_sample_rate = AppConfig.sentry_traces_sample_rate
  config.profiles_sample_rate = AppConfig.sentry_profiles_sample_rate
  config.excluded_exceptions += AppConfig.sentry_ignored_errors if AppConfig.sentry_ignored_errors

  config.traces_sampler = lambda do |sampling_context|
    logger.info("Sentry sampling context: #{sampling_context}")

    op = sampling_context.dig(:transaction_context, :op)
    transaction_name = op[:name]

    case op
    when /http/
      case transaction_name
      when /healthcheck/
        0.0
      when /api/
        0.5
      else
        0.1
      end
    when /sidekiq/
      0.01
    else
      0.0
    end
  end
end
# rubocop:enable Metrics/BlockLength
