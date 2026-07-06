# frozen_string_literal: true

module Update
  module Callbacks
    class RecordError < CallbackService
      SECURITY_UPDATE_NOT_POSSIBLE = "security_update_not_possible"

      def call
        details = error_details
        run.record_failure!(error_type: error_type, error_details: details)
        enqueue_vulnerability_issue_creation(details) if security_update_not_possible?
      end

      private

      attr_reader :run, :payload

      def error_type
        payload.fetch("error_type")
      end

      def security_update_not_possible?
        error_type == SECURITY_UPDATE_NOT_POSSIBLE
      end

      def enqueue_vulnerability_issue_creation(details)
        Vulnerabilities::IssueCreationJob.perform_later(run.id, details)
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to enqueue vulnerability issue creation")
      end

      def error_details
        details = (payload.fetch("error_details").presence || {}).deep_symbolize_keys

        details[:error_class] = "UnknownError" if details[:error_class].blank?
        details[:error_message] = "An unknown error occurred" if details[:error_message].blank?
        details[:error_backtrace] = "" if details[:error_backtrace].blank?

        details
      end
    end
  end
end
