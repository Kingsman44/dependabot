# frozen_string_literal: true

module Updater
  module Callbacks
    class ClosePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        Gitlab::MergeRequest::Close.call(project: project, config_entry: config_entry, change: change, run: run)
      end
    end
  end
end
