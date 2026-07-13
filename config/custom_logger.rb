# frozen_string_literal: true

require "rainbow/refinement"

# Common logger class
#
class CustomLogger
  LOG_COLORS = {
    "DEBUG" => :magenta,
    "INFO" => :green,
    "WARN" => :yellow,
    "ERROR" => :red
  }.freeze

  TIME_FORMAT = "%Y-%m-%d %H:%M:%S.%L"
  STANDALONE_MODE_TIME_FORMAT = "%Y/%m/%d %H:%M:%S.%L"

  class SimpleLogFormatter < Logger::Formatter
    def initialize(exclude_patterns = [])
      @exclude_patterns = exclude_patterns

      super()
    end

    def call(severity, time, _program_name, message)
      return if skip_message?(message)
      return standalone_mode_message(severity, time, message) if AppConfig.standalone?

      timestamp = time.in_time_zone(Rails.application.config.time_zone).strftime(TIME_FORMAT)
      prefix = "[#{timestamp}] #{severity.ljust(5)} -- "
      Rainbow(prefix).send(LOG_COLORS.fetch(severity, :silver)) + "#{message}\n"
    end

    private

    def skip_message?(message)
      @exclude_patterns.any? { |pattern| message.match?(pattern) }
    end

    def standalone_mode_message(severity, time, message)
      timestamp = time.in_time_zone(Rails.application.config.time_zone).strftime(STANDALONE_MODE_TIME_FORMAT)
      job_id = ENV["DEPENDABOT_JOB_ID"]
      "#{timestamp} #{severity}#{" <job_#{job_id}>" if job_id} #{message}\n"
    end
  end

  class << self
    # Common tagged logger
    #
    # @param [String] source
    # @param [Object] logdev
    # @param [String] log_level
    # @return [ActiveSupport::TaggedLogging]
    def logger(source:, logdev: :stdout, log_level: AppConfig.log_level, exclude_patterns: [])
      instance = ActiveSupport::Logger.new(log_device(source, logdev)).tap do |log|
        log.formatter = SimpleLogFormatter.new(exclude_patterns)
        log.level = log_level
      end

      ActiveSupport::TaggedLogging.new(instance)
    end

    private

    # :reek:ControlParameter

    # Log device
    #
    # @param [String] source
    # @return [Object]
    def log_device(source, logdev)
      return "log/#{source}.log" if logdev == :file || !AppConfig.log_stdout

      $stdout
    end
  end
end
