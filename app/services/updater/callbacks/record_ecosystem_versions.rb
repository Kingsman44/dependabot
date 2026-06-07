# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordEcosystemVersions < ApplicationService
      def initialize(run_store:, run:, payload:)
        @run_store = run_store
        @run = run
        @payload = payload
      end

      def call
        run_store.record_ecosystem_versions(run, payload.fetch("ecosystem_versions"))
      end

      private

      attr_reader :run_store, :run, :payload
    end
  end
end
