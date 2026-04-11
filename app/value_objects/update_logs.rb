# frozen_string_literal: true

# Thread local global log entry store
#
class UpdateLogs
  class << self
    # Capture log entry
    #
    # @param [String] level
    # @param [String] message
    # @return [void]
    def add(level:, message:, timestamp: Time.zone.now, app_component: AppConfig.app_component)
      msg = message.strip.capitalize.gsub(/\e\[(\d+)(?:;\d+)*m/, "")

      fetch.push({
        timestamp: timestamp,
        level: LogLevel.to_numeric(level),
        message: app_component.present? ? "[#{app_component}] #{msg}" : msg
      })
    end

    # Current run log
    #
    # @return [Array<Hash>]
    def fetch
      RequestStore.fetch(:log) { [] }
    end
  end
end
