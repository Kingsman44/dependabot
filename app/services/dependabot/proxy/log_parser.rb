# frozen_string_literal: true

module Dependabot
  module Proxy
    class LogParser < ApplicationService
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

        entry = JSON.parse(line)
        timestamp = Time.zone.parse(entry["timestamp"])
        return if timestamp.nil? || entry["message"].blank?

        {
          timestamp: timestamp,
          level: LOG_LEVEL,
          message: entry["message"]
        }
      rescue JSON::ParserError => e
        log(:debug, "Failed to parse log line as JSON: #{e.message}. Line content: #{line}")
        nil
      end
    end
  end
end
