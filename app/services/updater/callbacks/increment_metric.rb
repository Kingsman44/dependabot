# frozen_string_literal: true

module Updater
  module Callbacks
    class IncrementMetric < ApplicationService
      def initialize(payload:, **)
        @payload = payload
      end

      def call
        metric = Yabeda.metrics[payload.fetch("metric")]
        return unless metric

        metric.increment(payload.fetch("tags", {}))
      end

      private

      attr_reader :payload
    end
  end
end
