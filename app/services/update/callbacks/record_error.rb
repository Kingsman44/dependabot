# frozen_string_literal: true

module Update
  module Callbacks
    class RecordError < CallbackService
      SECURITY_UPDATE_NOT_POSSIBLE = "security_update_not_possible"

      def call
        details = error_details
        raw_details_json = raw_details.empty? ? nil : JSON.pretty_generate(raw_details)

        run.record_failure!(error_type, error_details: details, raw_details: raw_details_json)
        enqueue_vulnerability_issue_creation(raw_details) if security_update_not_possible?
      end

      private

      attr_reader :run, :payload

      def error_type
        @error_type ||= payload.fetch("error_type")
      end

      def raw_details
        @raw_details ||= (payload.fetch("error_details").presence || {}).deep_symbolize_keys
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
        {
          klass: raw_details[:error_class].presence || Failure::UNKNOWN_ERROR_KLASS,
          message: raw_details[:error_message].presence || Failure::UNKNOWN_ERROR_MESSAGE,
          backtrace: raw_details[:error_backtrace].presence || ""
        }
      end
    end
  end
end
