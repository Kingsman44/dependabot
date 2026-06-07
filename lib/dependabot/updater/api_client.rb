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

      # @param ecosystem_versions [Hash]
      # @return [void]
      def record_ecosystem_versions(ecosystem_versions:)
        post("record_ecosystem_versions", data: ecosystem_versions)
      end

      # @param dependencies [Array]
      # @param dependency_files [Array]
      # @return [void]
      def update_dependency_list(dependencies:, dependency_files:)
        post("update_dependency_list", data: { "dependencies" => dependencies, "dependency-files" => dependency_files })
      end

      # @param ecosystem_meta [Hash]
      # @return [void]
      def record_ecosystem_meta(ecosystem_meta:)
        post("record_ecosystem_meta", data: ecosystem_meta)
      end

      # @param base_commit_sha [String]
      # @return [void]
      def mark_as_processed(base_commit_sha:)
        patch("mark_as_processed", data: { "base-commit-sha" => base_commit_sha })
      end

      private

      # @param endpoint [String]
      # @param payload [Hash]
      # @return [void]
      def post(endpoint, payload)
        request(:post, endpoint, payload)
      end

      # @param endpoint [String]
      # @param payload [Hash]
      # @return [void]
      def patch(endpoint, payload)
        request(:patch, endpoint, payload)
      end

      # @param method [Symbol]
      # @param endpoint [String]
      # @param payload [Hash]
      # @return [void]
      def request(method, endpoint, payload)
        response = self.class.public_send(method, "#{api_url}/update_jobs/#{job_id}/#{endpoint}",
                                          request_options(payload))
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
