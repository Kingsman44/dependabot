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
      fetch.push({
        timestamp: timestamp,
        level: level,
        message: message,
        app_component: app_component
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
