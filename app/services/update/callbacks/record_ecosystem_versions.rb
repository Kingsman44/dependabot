# frozen_string_literal: true

module Update
  module Callbacks
    class RecordEcosystemVersions < CallbackService
      def call
        run.record_ecosystem_versions!(payload.fetch("ecosystem_versions"))
      end
    end
  end
end
