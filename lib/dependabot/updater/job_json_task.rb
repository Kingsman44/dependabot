# frozen_string_literal: true

require "dependabot/updater/api_client"
require "dependabot/updater/builder_context/service_context"
require "dependabot/updater/builder_context/standalone_context"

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
        save_job_json_file!
      rescue MissingEnvironmentVariablesError
        raise
      rescue StandardError => e
        ApiClient.call.record_update_job_error(
          error_type: "job_json_creation_failed",
          error_details: { "class" => e.class.name, "message" => e.message, "backtrace" => e.backtrace }
        )
        raise
      end

      private

      def validate_environment!
        missing_variables = REQUIRED_ENVIRONMENT_VARIABLES.select { |variable| ENV[variable].blank? }
        return if missing_variables.empty?

        raise MissingEnvironmentVariablesError,
              "Missing required environment variables for job json creation: #{missing_variables.join(', ')}"
      end

      def save_job_json_file!
        FileUtils.mkdir_p(File.dirname(job_path))

        File.write(
          job_path,
          JSON.pretty_generate(::Updater::JobJsonBuilder.call(context: context))
        )

        log(:debug, "Created upstream Dependabot job json in '#{job_path}'")
      end

      def context
        return BuilderContext::ServiceContext.new(run_id: ENV.fetch("DEPENDABOT_JOB_ID")) unless Rails.env.standalone?

        BuilderContext::StandaloneContext.new(
          project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
          package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
          directory: ENV["STANDALONE_DIRECTORY"],
          config_name: ENV["STANDALONE_CONFIG_NAME"]
        )
      end

      def job_path
        @job_path ||= ENV.fetch("DEPENDABOT_JOB_PATH")
      end
    end
  end
end
