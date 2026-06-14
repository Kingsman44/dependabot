# frozen_string_literal: true

module Updater
  module Callbacks
    class CreatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        Gitlab::MergeRequest::CreateFromChange.call(
          project: project,
          config_entry: config_entry,
          change: change,
          run: run
        )
      end
    end
  end
end
