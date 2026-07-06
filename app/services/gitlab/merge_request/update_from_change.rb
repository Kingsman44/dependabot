# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class UpdateFromChange < ApplicationService
      def initialize(change:, run:, config_entry:, project:, merge_request: nil, force_update: false)
        @change = change
        @run = run
        @config_entry = config_entry
        @project = project
        @merge_request = merge_request
        @force_update = force_update
        @skip_reason = nil
      end

      # Run merge request update workflow
      #
      # @return [MergeRequest]
      def call
        return log(:info, @skip_reason) unless update?
        return merge_request.tap { rebase_merge_request && log(:info, "Performed mr rebase") } if plain_rebase?

        pull_request_updater.update
        log(:info, "Perfmed full merge request recreate!")

        update_mr_attributes!
        record_affected_mr!
        merge_request
      end

      private

      attr_reader :project, :change, :run, :config_entry, :force_update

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
          source: source,
          base_commit: change.base_commit_sha,
          old_commit: merge_request.commit_message,
          pull_request_number: merge_request.iid,
          files: files
        )
      end

      # Gitlab merge request
      #
      # @return [Gitlab::ObjectifiedHash] Gitlab merge request instance
      def gitlab_merge_request
        @gitlab_merge_request ||= gitlab.merge_request(project.name, merge_request.iid)
      end

      # Merge request model instance
      #
      # @return [MergeRequest]
      def merge_request
        @merge_request ||= find_merge_request || raise(ApiError, "Merge request not found")
      end

      # Rebase strategy option
      #
      # @return [Hash] Rebase strategy configuration
      def rebase_strategy
        @rebase_strategy ||= config_entry.dig(:rebase_strategy, :strategy)
      end

      # Find merge request
      #
      # @return [MergeRequest, nil] Merge request instance or nil if not found
      def find_merge_request
        Gitlab::MergeRequest::FindForChange.call(project: project, run: run, change: change)
      end

      # Updated dependency files
      #
      # @return [Array<Dependabot::DependencyFile>] Array of updated dependency files
      def files
        change.updated_dependency_files.map do |file|
          Dependabot::DependencyFile.new(
            name: file.fetch("name"), content: file["content"], directory: file.fetch("directory", "/")
          )
        end
      end

      # Dependabot source
      #
      # @return [Dependabot::Source] Dependabot source instance
      def source
        Dependabot::Source.new(
          provider: "gitlab",
          hostname: AppConfig.gitlab_url.host,
          api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
          repo: project.name,
          directory: config_entry[:directory],
          branch: config_entry[:branch]
        )
      end

      # Determine if update is needed
      #
      # @return [Boolean] true if update is needed, false otherwise
      def update?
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
        gitlab_merge_request.to_h.dig("head_pipeline", "status") == "failed"
      end

      # Determine if merge request has conflicts
      #
      # @return [Boolean] true if merge request has conflicts, false otherwise
      def conflicts?
        gitlab_merge_request["has_conflicts"]
      end

      # @return [Boolean]
      def force_update?
        force_update
      end

      # Update existing merge request attributes
      #
      # @return [void]
      def update_mr_attributes!
        if merge_request.commit_message == change.commit_message && merge_request.dependency_changes == change.dependencies # rubocop:disable Layout/LineLength
          return
        end

        merge_request.update!({
          commit_message: change.commit_message,
          dependency_changes: change.dependencies
        }.compact)
      end

      # Record affected merge request
      #
      # @return [void]
      def record_affected_mr!
        run.record_pull_request!(merge_request)
      end
    end
  end
end
