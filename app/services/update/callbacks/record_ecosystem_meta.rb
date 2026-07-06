# frozen_string_literal: true

module Update
  module Callbacks
    class RecordEcosystemMeta < CallbackService
      def call
        run.record_ecosystem_meta!(payload)
      end
    end
  end
end
