# frozen_string_literal: true

require "rainbow/refinement"

# Common logger class
#
class DependabotLogger
  LOG_COLORS = {
    "DEBUG" => :magenta,
    "INFO" => :green,
    "WARN" => :yellow,
    "ERROR" => :red
  }.freeze

  class SimpleLogFormatter < Sidekiq::Logger::Formatters::Base
    # :reek:LongParameterList
    def call(severity, time, _program_name, message)
      prefix = "[#{time}] #{severity.ljust(5)} -- "

      Rainbow(prefix).send(LOG_COLORS.fetch(severity, :silver)) + "#{message}\n"
    end
  end

  class << self
    # Common tagged logger
    #
    # @param [String] source
    # @param [Object] logdev
    # @return [ActiveSupport::Logger]
    def logger(source:, logdev: :stdout)
      ActiveSupport::Logger.new(log_device(source, logdev)).tap do |log|
        log.formatter = SimpleLogFormatter.new
        log.level = AppConfig.log_level
      end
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
