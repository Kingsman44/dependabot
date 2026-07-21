# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class Updater < ApplicationService
      include StandaloneModeConcern

      def initialize(merge_request:, mr_context:, run:, force_update: false)
        @merge_request = merge_request
        @mr_context = mr_context
        @run = run
        @force_update = force_update
        @skip_reason = nil
      end

      # Run merge request update workflow
      #
      # @return [MergeRequest]
      def call
        return log(:info, @skip_reason) unless update?
        return rebase_and_record if plain_rebase?

        pull_request_updater.update
        log(:info, "Performed full merge request recreate!")

        record_affected_mr!
      end

      private

      attr_reader :run, :force_update

      # The merge request context
      #
      # @return [Gitlab::MergeRequest::Context]
      attr_reader :mr_context

      # The Gitlab merge request to update
      #
      # @return [Gitlab::ObjectifiedHash]
      attr_reader :merge_request

      delegate :project, :change, :config_entry, to: :mr_context

      # @return [Gitlab::ObjectifiedHash]
      def rebase_and_record
        merge_request.tap do
          rebase_merge_request
          log(:info, "Performed mr rebase")
          record_affected_mr!
        end
      end

      # Rebase gitlab merge request
      #
      # @return [void]
      def rebase_merge_request
        gitlab.rebase_merge_request(project.name, merge_request.iid)
      end

      # Upstream pull request updater
      #
      # @return [Dependabot::PullRequestUpdater] Pull request updater instance
      def pull_request_updater
        Dependabot::PullRequestUpdater.new(
          credentials: Credentials.call(project.gitlab_access_token, metadata: false),
          source: mr_context.source,
          base_commit: change.base_commit_sha,
          old_commit: merge_request.sha,
          pull_request_number: merge_request.iid,
          files: mr_context.dependency_files
        )
      end

      # Rebase strategy option
      #
      # @return [Hash] Rebase strategy configuration
      def rebase_strategy
        @rebase_strategy ||= config_entry.dig(:rebase_strategy, :strategy)
      end

      # Determine if update is needed
      #
      # @return [Boolean] true if update is needed, false otherwise
      def update?
        if DependabotConfig.dry_run?
          @skip_reason = "Skipping mr update, dry run enabled"
          return false
        end

        return true if force_update?

        if rebase_strategy == Dependabot::Options::Rebase::NONE
          @skip_reason = "Skipping mr update, rebase strategy set to none"
          return false
        end

        if !conflicts? && !(rebase_strategy == Dependabot::Options::Rebase::ALL || rebase_on_failed_pipeline?)
          @skip_reason = "Skipping mr update, no conflicts present and rebase on failed pipeline not enabled"
          return false
        end

        true
      end

      # Determine if plain rebase is needed
      #
      # @return [Boolean] true if plain rebase is needed, false otherwise
      def plain_rebase?
        return false if force_update?

        !conflicts? && (rebase_strategy == Dependabot::Options::Rebase::ALL || rebase_on_failed_pipeline?)
      end

      # Determine if rebase on failed pipeline is needed
      #
      # @return [Boolean]
      def rebase_on_failed_pipeline?
        config_entry.dig(:rebase_strategy, :on_failed_pipeline) && pipeline_failed?
      end

      # Determine if pipeline has failed
      #
      # @return [Boolean] true if pipeline has failed, false otherwise
      def pipeline_failed?
        merge_request.to_h.dig("head_pipeline", "status") == "failed"
      end

      # Determine if merge request has conflicts
      #
      # @return [Boolean] true if merge request has conflicts, false otherwise
      def conflicts?
        merge_request.has_conflicts
      end

      # @return [Boolean]
      def force_update?
        force_update
      end

      # Record affected MR and return it
      #
      # @return [MergeRequest]
      def record_affected_mr!
        run.job.merge_requests.find_by!(iid: merge_request.iid).tap do |mr|
          run.record_pull_request!(mr, action: Update::MergeRequestResult::UPDATED)
        end
      end
    end
  end
end
