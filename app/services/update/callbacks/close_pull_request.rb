# frozen_string_literal: true

module Update
  module Callbacks
    class ClosePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        Gitlab::MergeRequest::Closer.call(
          project: project,
          config_entry: config_entry,
          run: run,
          change: Gitlab::MergeRequest::Change.new(payload: payload, run: run)
        )
      end
    end
  end
end
