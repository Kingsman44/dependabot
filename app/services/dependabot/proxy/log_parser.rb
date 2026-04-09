# frozen_string_literal: true

module Dependabot
  module Proxy
    class LogParser < ApplicationService
      TIMESTAMP_PATTERN = %r{\A(\d{4}/\d{2}/\d{2}\s\d{2}:\d{2}:\d{2})\s(.*)\z}

      # @param [String, nil] log_output raw proxy log string
      def initialize(log_output)
        @log_output = log_output
      end

      # @return [Array<Hash>] parsed log entries
      def call
        return [] if log_output.blank?

        log_output.each_line.filter_map { |line| parse_line(line.strip) }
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
            level: "info",
            message: "[proxy] #{match[2]}"
          }
        else
          { timestamp: Time.zone.now, level: "info", message: "[proxy] #{line}" }
        end
      end
    end
  end
end
