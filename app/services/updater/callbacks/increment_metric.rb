# frozen_string_literal: true

module Updater
  module Callbacks
    class IncrementMetric < ApplicationService
      def initialize(payload:, **)
        @payload = payload
      end

      def call
        Yabeda.public_send(payload.fetch("metric")).increment(payload.fetch("tags", {}))
      end

      private

      attr_reader :payload
    end
  end
end
