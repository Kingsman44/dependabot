# frozen_string_literal: true

module Updater
  module PostUpdate
    class ObsoleteMrCleanup < ApplicationService
      # @param run [Update::Run]
      def initialize(run:)
        @run = run
      end

      # @return [void]
      def call
        # TODO: Close stale open merge requests superseded by updater create/update/close callbacks.
      end

      private

      attr_reader :run
    end
  end
end
