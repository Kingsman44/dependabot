# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordWarning < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        run_store.record_warning(
          run,
          warn_type: payload.fetch("warn_type"),
          warn_title: payload.fetch("warn_title"),
          warn_description: payload.fetch("warn_description")
        )
      end

      private

      attr_reader :run_store, :run, :payload
    end
  end
end
