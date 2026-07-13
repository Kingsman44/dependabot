# frozen_string_literal: true

module Dependabot
  module Job
    class SkipJobError < StandardError; end

    class Creator < ApplicationService
      include StandaloneModeConcern

      REQUIRED_ENVIRONMENT_VARIABLES = %w[
        DEPENDABOT_API_URL
        DEPENDABOT_JOB_ID
        DEPENDABOT_JOB_PATH
      ].freeze

      def call
        validate_environment!
        decrypt_job_token!
        initialize_merge_request_budget!
        save_job_json_file!
      rescue StandardError => e
        unless e.is_a?(Dependabot::Job::NoApplicableVulnerabilitiesError)
          log_error(e, message_prefix: "Failed to create job json file")
        end

        raise e
      end

      private

      delegate :config_entry, :run, to: :context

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

      def context
        @context ||= Context.new(run_id: run_id.to_i)
      end

      def mr_limit
        @mr_limit ||= if run.security_updates_only
                        config_entry.fetch(:open_security_merge_requests_limit)
                      else
                        config_entry.fetch(:open_merge_requests_limit)
                      end
      end

      # Open MergeRequest count for the current run
      #
      # @return [Integer]
      def open_merge_request_count
        run.job.merge_requests.where(state: "opened", security_update: run.security_updates_only).count
      end

      # Validate required environment variables for job json creation
      #
      # @return [void]
      def validate_environment!
        missing_variables = REQUIRED_ENVIRONMENT_VARIABLES.select { |variable| ENV[variable].blank? }
        return if missing_variables.empty?

        raise "Missing required environment variables for job json creation: #{missing_variables.join(', ')}"
      end

      # Decrypt job json token and store it in a file
      #
      # @return [void]
      def decrypt_job_token!
        return if ENV["DEPENDABOT_JOB_TOKEN"].present?

        FileUtils.mkdir_p(File.dirname(token_path))
        File.write(token_path, EncryptHelper.decrypt_deterministic(ENV.fetch("ENCRYPTED_DEPENDABOT_JOB_TOKEN")))
      end

      # Initialize allowed new merge request creation count for the run
      # Defaults to -1 (unlimited) if the run is updating a pull request or the limit is negative
      #
      # @return [void]
      def initialize_merge_request_budget!
        return if run.updating_pull_request? || mr_limit.negative?

        log(:info, "Calculating maximum merge request limit for current run")
        count = open_merge_request_count
        log(:info, "  existing open merge request count: #{count}, open merge request limit: #{mr_limit}")
        limit = [mr_limit - count, 0].max
        context.run.update!(merge_request_budget: limit)
        log(:info, "  maximum merge request limit for run set to #{limit}")
      end

      # Create and save job json file
      #
      # @return [void]
      def save_job_json_file!
        log(:info, "Creating job json file for run id '#{run_id}' at '#{job_path}'")
        job_json = JsonBuilder.call(context: context, repo_contents_path: repo_contents_path)

        FileUtils.mkdir_p(File.dirname(job_path))
        File.write(job_path, JSON.generate(job_json))
      end
    end
  end
end
