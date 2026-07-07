# frozen_string_literal: true

module Update
  module Callbacks
    class UpdatePullRequest < CallbackService
      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        raise("not implemented!")
      end
    end
  end
end
