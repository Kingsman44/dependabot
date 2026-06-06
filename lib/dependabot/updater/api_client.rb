# frozen_string_literal: true

require "json"
require "httparty"

module Dependabot
  module Updater
    class ApiClient < ApplicationService
      include HTTParty

      def call
        self
      end

      # @param error_type [String]
      # @param error_details [Hash]
      # @return [void]
      def record_update_job_error(error_type:, error_details:)
        post("record_update_job_error", data: { "error-type" => error_type, "error-details" => error_details })
      end

      private

      # @param endpoint [String]
      # @param payload [Hash]
      # @return [void]
      def post(endpoint, payload)
        response = self.class.post("#{api_url}/update_jobs/#{job_id}/#{endpoint}", request_options(payload))
        raise("Dependabot API request failed with #{response.code}") unless response.success?
      end

      # @param payload [Hash]
      # @return [Hash]
      def request_options(payload)
        {
          body: JSON.generate(payload),
          headers: { "Authorization" => "Bearer #{job_token}", "Content-Type" => "application/json" }
        }
      end

      def api_url
        ENV.fetch("DEPENDABOT_API_URL")
      end

      def job_id
        ENV.fetch("DEPENDABOT_JOB_ID")
      end

      def job_token
        ENV.fetch("DEPENDABOT_JOB_TOKEN")
      end
    end
  end
end
