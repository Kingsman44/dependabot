# frozen_string_literal: true

require "dependabot/pull_request_creator/branch_namer"

module Update
  module Callbacks
    # This callback is used for both creating and updating merge requests in order to avoid having to
    #   trigger separate run just for existing merge request updates
    class CreatePullRequest < CallbackService
      include StandaloneModeConcern

      def initialize(run:, payload:)
        @run = run
        @payload = payload
      end

      def call
        return log(:info, "Closed merge request exists: skipping merge request creation") if closed_mr_exists?

        if existing_merge_request.nil?
          log(:info, "Creating merge request for '#{change.dependency_names}'")
          return create_merge_request
        end

        log(:info, "Updating merge request !#{existing_merge_request.iid}")
        update_existing_merge_request
      end

      private

      # Change object
      #
      # @return [Gitlab::MergeRequest::Change]
      def change
        @change ||= Gitlab::MergeRequest::Change.new(payload: payload, run: run)
      end

      # MR context
      #
      # @return [Gitlab::MergeRequest::Context]
      def mr_context
        @mr_context ||= Gitlab::MergeRequest::Context.new(
          project: project,
          config_entry: config_entry,
          change: change
        )
      end

      # Dependency vulnerabilities context
      #
      # @return [Gitlab::Vulnerabilities::DependenciesContext]
      def vulnerability_context
        @vulnerability_context ||= Gitlab::Vulnerabilities::DependenciesContext.new(
          config_entry: config_entry,
          dependencies: mr_context.dependencies
        )
      end

      # Branch name for current dependency change
      #
      # @return [String]
      def branch_name
        @branch_name ||= Dependabot::PullRequestCreator::BranchNamer.new(
          dependencies: mr_context.dependencies,
          files: mr_context.dependency_files,
          target_branch: mr_context.source.branch,
          dependency_group: Gitlab::MergeRequest::DependencyGroup.build(change: change, config_entry: config_entry),
          separator: config_entry[:branch_name_separator] || "/",
          prefix: config_entry[:branch_name_prefix] || "dependabot",
          max_length: config_entry[:branch_name_max_length] || 100,
          includes_security_fixes: vulnerability_context.fixed_vulnerabilities.values.flatten.any?
        ).new_branch_name
      end

      # Existing merge request
      #
      # @return [MergeRequest, Gitlab::ObjectifiedHash, nil]
      def existing_merge_request
        return @existing_merge_request if defined?(@existing_merge_request)
        return @existing_merge_request = run.target_merge_request if run.target_merge_request&.state == "opened"

        @existing_merge_request = find_mr_by_branch
      end

      # Look up existing merge request by branch name
      #
      # @return [MergeRequest, Gitlab::ObjectifiedHash, nil]
      def find_mr_by_branch
        run.job.merge_requests.find_by(branch: branch_name)
      end

      # Check if a closed merge request exists for the branch
      #
      # @return [Boolean]
      def closed_mr_exists?
        existing_merge_request&.state == "closed"
      end

      # Create merge request
      #
      # @return [MergeRequest]
      def create_merge_request
        Gitlab::MergeRequest::Creator.call(
          mr_context: mr_context,
          vulnerability_context: vulnerability_context,
          run: run
        )
      end

      # Update existing merge request
      #
      # @return [MergeRequest]
      def update_existing_merge_request
        merge_request = if existing_merge_request.is_a?(Gitlab::ObjectifiedHash)
                          existing_merge_request
                        else
                          gitlab.merge_request(project.name, existing_merge_request.iid)
                        end

        Gitlab::MergeRequest::Updater.call(
          mr_context: mr_context,
          vulnerability_context: vulnerability_context,
          run: run,
          merge_request: merge_request,
          force_update: true
        )
      end
    end
  end
end
