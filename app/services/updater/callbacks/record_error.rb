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
          error_details: payload.fetch("error_details")
        )
      end

      private

      attr_reader :run, :payload
    end
  end
end
