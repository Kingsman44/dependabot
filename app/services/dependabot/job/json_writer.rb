# frozen_string_literal: true

module Dependabot
  module Job
    class JsonWriter < ApplicationService
      REQUIRED_ENVIRONMENT_VARIABLES = %w[
        DEPENDABOT_API_URL
        DEPENDABOT_JOB_ID
        DEPENDABOT_JOB_PATH
        DEPENDABOT_JOB_TOKEN_FILE
        ENCRYPTED_DEPENDABOT_JOB_TOKEN
      ].freeze

      def call
        validate_environment!
        decrypt_job_token!
        save_job_json_file!
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to create job json file")
        raise e
      end

      private

      def validate_environment!
        missing_variables = REQUIRED_ENVIRONMENT_VARIABLES.select { |variable| ENV[variable].blank? }
        return if missing_variables.empty?

        raise "Missing required environment variables for job json creation: #{missing_variables.join(', ')}"
      end

      def decrypt_job_token!
        FileUtils.mkdir_p(File.dirname(token_path))
        File.write(token_path, EncryptHelper.decrypt_deterministic(ENV.fetch("ENCRYPTED_DEPENDABOT_JOB_TOKEN")))
      end

      def save_job_json_file!
        log(:info, "Creating job json file for run id '#{run_id}' at '#{job_path}'")
        FileUtils.mkdir_p(File.dirname(job_path))
        File.write(job_path, JSON.generate(job_json))
      end

      def job_json
        JsonBuilder.call(context: context, repo_contents_path: repo_contents_path)
      end

      def context
        return Context::Service.new(run_id: run_id) unless Rails.env.standalone?

        Context::Standalone.new(
          project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
          package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
          directory: ENV["STANDALONE_DIRECTORY"],
          config_name: ENV["STANDALONE_CONFIG_NAME"]
        )
      end

      def token_path
        @token_path ||= ENV.fetch("DEPENDABOT_JOB_TOKEN_FILE")
      end

      def job_path
        @job_path ||= ENV.fetch("DEPENDABOT_JOB_PATH")
      end

      def repo_contents_path
        @repo_contents_path ||= ENV.fetch("DEPENDABOT_REPO_CONTENTS_PATH")
      end

      def run_id
        @run_id ||= ENV.fetch("DEPENDABOT_JOB_ID")
      end
    end
  end
end
