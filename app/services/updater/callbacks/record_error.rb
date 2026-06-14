# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordError < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        run.record_failure!(
          error_type: payload.fetch("error_type"),
          error_details: error_details
        )
      end

      private

      attr_reader :run, :payload

      def error_details
        details = (payload.fetch("error_details").presence || {}).deep_symbolize_keys

        details[:error_class] = "UnknownError" if details[:error_class].blank?
        details[:error_message] = "An unknown error occurred" if details[:error_message].blank?
        details[:error_backtrace] = "" if details[:error_backtrace].blank?

        details
      end
    end
  end
end
