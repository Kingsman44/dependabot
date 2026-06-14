# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordEcosystemMeta < CallbackService
      def call
        run.record_ecosystem_meta!(payload)
      end
    end
  end
end
