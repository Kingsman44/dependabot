# frozen_string_literal: true

module Dependabot
  module Proxy
    class LogParser < ApplicationService
      TIMESTAMP_PATTERN = %r{\A(\d{4}/\d{2}/\d{2}\s\d{2}:\d{2}:\d{2})\s(.*)\z}
      LOG_LEVEL = "debug"

      # @param [Array, nil] log_output raw proxy log lines
      def initialize(log_output)
        @log_output = log_output
      end

      # @return [Array<Hash>] structured log entries
      def call
        return [] if log_output.blank?

        log_output.filter_map { |line| parse_line(line) }
      end

      private

      attr_reader :log_output

      # @param [String] line
      # @return [Hash, nil]
      def parse_line(line)
        return if line.blank?

        match = line.match(TIMESTAMP_PATTERN)
        if match
          {
            timestamp: Time.zone.strptime(match[1], "%Y/%m/%d %H:%M:%S").utc,
            level: LOG_LEVEL,
            message: match[2]
          }
        else
          { timestamp: Time.zone.now, level: LOG_LEVEL, message: line }
        end
      end
    end
  end
end
