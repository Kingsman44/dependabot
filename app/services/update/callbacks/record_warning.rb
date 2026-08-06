# frozen_string_literal: true

module Update
  module Callbacks
    class RecordWarning < CallbackService
      def call
        # custom patch in core code always triggers warning when limit is reached
        if fail_on_limit_reached?
          return run.record_failure!(
            error_type: "open_pull_request_limit_reached",
            error_details: Gitlab::MergeRequest::LimitReached.new(payload.fetch("warn_description"))
          )
        end

        run.record_warning!(
          warn_type: payload.fetch("warn_type"),
          warn_title: payload.fetch("warn_title"),
          warn_description: payload.fetch("warn_description")
        )
      end

      private

      def fail_on_limit_reached?
        return false unless payload.fetch("warn_type") == "open_pull_request_limit_reached"

        run.job.config_entry[:fail_on_merge_request_limit_reached]
      end
    end
  end
end
