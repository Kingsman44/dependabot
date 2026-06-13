# frozen_string_literal: true

module Updater
  module PostUpdate
    class ObsoleteMrCleanup < ApplicationService
      # @param update_job [Update::Job]
      def initialize(update_job:)
        @update_job = update_job
      end

      # @return [void]
      def call
        # TODO: Close stale open merge requests superseded by updater create/update/close callbacks.
      end

      private

      attr_reader :update_job
    end
  end
end
