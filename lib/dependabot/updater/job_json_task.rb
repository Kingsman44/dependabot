# frozen_string_literal: true

require "fileutils"
require "json"
require "dependabot/updater/api_client"
require "dependabot/updater/builder_context"

module Dependabot
  module Updater
    class JobJsonTask < ApplicationService
      def call
        FileUtils.mkdir_p(File.dirname(job_path))
        File.write(job_path, JSON.pretty_generate(::Updater::JobJsonBuilder.call(context: context)))
        log(:debug, "Created upstream Dependabot job json in '#{job_path}'")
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

      # @param error [StandardError]
      # @return [Hash]
      def error_details(error)
        { "class" => error.class.name, "message" => error.message, "backtrace" => error.backtrace }
      end
    end
  end
end
