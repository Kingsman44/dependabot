# frozen_string_literal: true

module Entities
  module Update
    class LogEntry < Grape::Entity
      format_with(:utc) { |dt| dt&.utc }

      expose :timestamp, format_with: :utc, documentation: { type: DateTime, desc: "Log entry timestamp" }
      expose :message, documentation: { type: String, desc: "Log entry message" }
      expose :level, as: :log_level, documentation: { type: String, desc: "Log entry level" } do |entry, _options|
        LogLevel.to_s(entry.level)
      end

      # Example response hash
      #
      # @return [Hash]
      def self.example_response
        {
          timestamp: Time.zone.now.utc,
          log_level: "INFO",
          message: "Log message"
        }
      end
    end
  end
end
