# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordError < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        run_store.record_failure(
          run,
          error_type: payload.fetch("error_type"),
          error_details: payload.fetch("error_details")
        )
      end

      private

      attr_reader :run_store, :run, :payload
    end
  end
end
