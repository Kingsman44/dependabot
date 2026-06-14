# frozen_string_literal: true

module Updater
  module Callbacks
    class RecordWarning < CallbackService
      def call
        run.record_warning!(
          warn_type: payload.fetch("warn_type"),
          warn_title: payload.fetch("warn_title"),
          warn_description: payload.fetch("warn_description")
        )
      end
    end
  end
end
