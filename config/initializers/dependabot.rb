# frozen_string_literal: true

require "dependabot/pull_request_updater"

class Experiments
  FEATURES = {
    enable_shared_helpers_command_timeout: true,
    enable_exclude_paths_subdirectory_manifest_files: true,
    enable_enhanced_error_details_for_updater: true,
    record_update_job_unknown_error: true,
    grouped_updates_experimental_rules: true,
    individual_prs_for_semver_excluded_dependencies: true
  }.freeze
end

# Dependabot patches
#
module Dependabot
  module Docker
    class FileFetcher
      public :fetch_files
    end
  end

  module Clients
    # Add additional logging and retry-able errors
    #
    class GitlabWithRetries
      delegate :log, to: :ApplicationHelper

      alias_method :old_initialize, :initialize

      def initialize(**args)
        @retry_interval = AppConfig.gitlab_api_max_retry_interval
        old_initialize(**args, max_retries: AppConfig.gitlab_api_max_retry)
      end

      def retry_connection_failures
        retry_attempt = 0

        begin
          yield
        rescue Gitlab::Error::TooManyRequests => e
          retry_attempt += 1
          handle_too_many_requests(e)
          retry
        rescue Gitlab::Error::MethodNotAllowed, Gitlab::Error::NotAcceptable, *RETRYABLE_ERRORS => e
          retry_attempt += 1
          handle_error(e, retry_attempt)
          retry
        end
      end

      def handle_too_many_requests(error)
        response = error.instance_variable_get(:@response)
        retry_after = response.respond_to?(:headers) ? response.headers["Retry-After"]&.to_i : nil
        raise(error) unless retry_after

        log(:warn, "GitLab rate limit reached. Waiting for #{retry_after} sec before retrying.") && sleep(retry_after)
      end

      def handle_error(error, retry_attempt)
        raise(error) unless retry_attempt <= @max_retries

        log(:warn, "Gitlab request failed with: '#{error}'. Retrying...") && sleep(@retry_interval)
      end
    end
  end
end

Experiments::FEATURES.each { |name, value| Dependabot::Experiments.register(name, value) }
