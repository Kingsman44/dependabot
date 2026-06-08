# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordEcosystemMeta < ApplicationService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        run.record_ecosystem_meta!(payload)
      end

      private

      attr_reader :run, :payload
    end
  end
end
