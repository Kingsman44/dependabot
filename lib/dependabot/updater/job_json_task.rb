# frozen_string_literal: true

require "fileutils"
require "json"
require "dependabot/updater/api_client"
require "dependabot/updater/builder_context"

module Dependabot
  module Updater
    class JobJsonTask < ApplicationService
      REQUIRED_ENVIRONMENT_VARIABLES = %w[
        DEPENDABOT_API_URL
        DEPENDABOT_JOB_ID
        DEPENDABOT_JOB_PATH
        DEPENDABOT_JOB_TOKEN
      ].freeze

      class MissingEnvironmentVariablesError < StandardError; end

      def call
        validate_environment!
        FileUtils.mkdir_p(File.dirname(job_path))
        File.write(job_path, JSON.pretty_generate(::Updater::JobJsonBuilder.call(context: context)))
        log(:debug, "Created upstream Dependabot job json in '#{job_path}'")
      rescue MissingEnvironmentVariablesError
        raise
      rescue StandardError => e
        ApiClient.call.record_update_job_error(error_type: "job_json_creation_failed", error_details: error_details(e))
        raise
      end

      private

      def context
        @context ||= BuilderContext.from_env
      end

      def job_path
        ENV.fetch("DEPENDABOT_JOB_PATH")
      end

      def validate_environment!
        missing_variables = REQUIRED_ENVIRONMENT_VARIABLES.select { |variable| ENV[variable].blank? }
        return if missing_variables.empty?

        raise MissingEnvironmentVariablesError,
              "Missing required environment variables for job json creation: #{missing_variables.join(', ')}"
      end

      # @param error [StandardError]
      # @return [Hash]
      def error_details(error)
        { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
      end
    end
  end
end
