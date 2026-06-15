# frozen_string_literal: true

require "dependabot/pull_request_updater"

# Enable experiment for PullRequestCreator to pick it up when building pr
Dependabot::Experiments.register(:grouped_updates_experimental_rules, true)

# Dependabot patches
#
module Dependabot
  module Docker
    class FileFetcher
      public :fetch_files
    end
  end

  class PullRequestUpdater
    class Gitlab
      # Hacky method override to be able to pass old commit message directly to pr updater
      #
      # @return [String]
      def commit_being_updated
        Struct.new(:title).new(old_commit)
      end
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
