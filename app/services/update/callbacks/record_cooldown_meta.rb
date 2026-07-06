# frozen_string_literal: true

module Update
  module Callbacks
    class RecordCooldownMeta < CallbackService
      def call
        run.record_cooldown_meta!(payload)
      end
    end
  end
end
