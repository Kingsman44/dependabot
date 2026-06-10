# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordEcosystemVersions < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        run.record_ecosystem_versions!(payload.fetch("ecosystem_versions"))
      end

      private

      attr_reader :run, :payload
    end
  end
end
