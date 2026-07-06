# frozen_string_literal: true

module Gitlab
  module MergeRequest
    # rubocop:disable Metrics/ClassLength
    class CreateFromChange < ApplicationService
      include StandaloneModeConcern

      def initialize(project:, config_entry:, change:, run:, newer_version_update: false)
        @project = project
        @config_entry = config_entry
        @change = change
        @run = run
        @newer_version_update = newer_version_update
      end

      # Create dependency update merge request
      #
      # @return [MergeRequest, nil] The created merge request or nil if not created
      def call
        return log(:info, "Dry run: skipping merge request creation") if DependabotConfig.dry_run?
        return log(:info, "Closed merge request exists: skipping merge request creation") if closed_merge_request

        gitlab_mr = gitlab_creator.create
        return unless gitlab_mr

        log(:info, <<~MSG)
          Created merge request !#{gitlab_mr.iid} for #{change.main_dependency} (#{change.previous_versions} -> #{change.current_versions})
        MSG

        close_superseded_merge_requests(gitlab_mr) if newer_version_update
        persist_merge_request!(gitlab_mr).tap do
          run.record_pull_request!(merge_request)

          add_severity_labels
          approve
          accept
          unsubscribe
        end
      end

      private

      attr_reader :project, :config_entry, :change, :run, :merge_request, :newer_version_update

      delegate :iid, to: :merge_request

      # Persist merge request
      #
      # @param [Gitlab::ObjectifiedHash] gitlab_mr
      # @return [MergeRequest]
      def persist_merge_request!(gitlab_mr)
        @merge_request = ::MergeRequest.create!(merge_request_attributes(gitlab_mr))
      end

      # Pr context
      #
      # @return [PullRequestContext]
      def pull_request_context
        @pull_request_context ||= PullRequestContext.new(
          project: project,
          config_entry: config_entry,
          change: change
        )
      end

      # Vulnerability context
      #
      # @return [VulnerabilityContext]
      def vulnerability_context
        @vulnerability_context ||= VulnerabilityContext.new(
          config_entry: config_entry,
          dependencies: pull_request_context.dependencies
        )
      end

      # Mr auto-mergeable?
      #
      # @return [Boolean]
      def auto_mergeable?
        return @auto_mergeable if defined?(@auto_mergeable)

        @auto_mergeable = Utils::AutoMergeResolver.call(
          config_entry: config_entry,
          dependencies: pull_request_context.dependencies,
          vulnerable: vulnerability_context.vulnerable?
        )
      end

      # Gitlab creator
      #
      # @return [Gitlab::MergeRequest::Creator]
      def gitlab_creator
        @gitlab_creator ||= pull_request_creator.send(:gitlab_creator)
      end

      # Squash?
      #
      # @return [Boolean]
      def squash?
        auto_mergeable? && !auto_merge_squash.nil?
      end

      # Auto merge squash
      #
      # @return [Boolean, nil]
      def auto_merge_squash
        config_entry.dig(:auto_merge, :squash)
      end

      # Pull request creator
      #
      # @return [Dependabot::PullRequestCreator]
      def pull_request_creator
        Dependabot::PullRequestCreator.new(
          source: pull_request_context.source,
          base_commit: change.base_commit_sha,
          dependencies: pull_request_context.dependencies,
          files: pull_request_context.dependency_files,
          credentials: Credentials.call(project.gitlab_access_token, metadata: false),
          github_redirection_service: "github.com",
          dependency_group: Utils::DependencyGroup.call(change: change, config_entry: config_entry),
          vulnerabilities_fixed: vulnerability_context.fixed_vulnerabilities,
          **Utils::PrMessageOptions.call(
            change: change,
            config_entry: config_entry,
            vulnerable: vulnerability_context.vulnerable?,
            production: pull_request_context.production?
          ),
          **Utils::CreationOptions.call(
            project: project,
            config_entry: config_entry,
            files: pull_request_context.dependency_files,
            auto_mergeable: auto_mergeable?
          )
        )
      end

      # Merge request attributes
      #
      # @param [Gitlab::ObjectifiedHash] gitlab_mr
      # @return [MergeRequest]
      def merge_request_attributes(gitlab_mr)
        {
          project: project,
          job: run.job,
          id: gitlab_mr.id,
          iid: gitlab_mr.iid,
          web_url: gitlab_mr.web_url,
          package_ecosystem: config_entry[:package_ecosystem],
          directory: config_entry[:directory],
          state: "opened",
          auto_merge: auto_mergeable?,
          squash: squash?,
          security_update: run.security_updates_only,
          config_name: config_entry[:name],
          vulnerabilities: vulnerability_context.vulnerabilities,
          update_from: change.previous_versions,
          update_to: change.current_versions,
          main_dependency: change.main_dependency,
          branch: gitlab_creator.branch_name,
          target_branch: pull_request_context.source.branch,
          commit_message: gitlab_creator.commit_message,
          dependency_file_dir: change.directory,
          dependency_group_name: change.dependency_group_name,
          dependency_changes: change.dependencies
        }
      end

      # Close superseded merge request
      #
      # @return [void]
      def close_superseded_merge_requests(gitlab_mr)
        Gitlab::MergeRequest::CloseSuperseded.call(
          project: project,
          config_entry: config_entry,
          change: change,
          new_merge_request: gitlab_mr
        )
      end

      # Add severity labels to the merge request
      #
      # @return [void]
      def add_severity_labels
        Utils::SeverityLabeler.call(
          project: project,
          merge_request: merge_request,
          vulnerabilities: vulnerability_context.vulnerabilities
        )
      end

      # Approve the merge request
      #
      # @return [void]
      def approve
        return unless config_entry[:auto_approve]

        log(:debug, "Approving merge request !#{iid}")
        gitlab.approve_merge_request(project.name, iid)
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to approve merge request !#{iid}")
      end

      # In deploy mode mr is accepted async based on status of pipeline run
      # Revert to setting auto-merge if app is not integrated
      #
      # @return [void]
      def accept
        return if AppConfig.integrated?
        return unless auto_mergeable?

        delay_auto_merge
        config_entry.dig(:auto_merge, :merge_train) ? add_to_merge_train : merge
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to accept merge request !#{iid}")
      end

      # Merge mr immediately by accepting it
      #
      # @return [void]
      def merge
        log(:debug, "Accepting merge request !#{iid}")
        gitlab.accept_merge_request(
          project.name,
          iid,
          merge_when_pipeline_succeeds: true,
          squash: auto_merge_squash
        )
      end

      # Add merge request to merge train
      #
      # @return [void]
      def add_to_merge_train
        log(:debug, "Adding merge request !#{iid} to merge train")
        gitlab.add_merge_request_to_merge_train(
          project.name,
          iid,
          when_pipeline_succeeds: true,
          squash: auto_merge_squash
        )
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to add merge request !#{iid} to merge train")
      end

      # Delay auto merge
      #
      # @return [void]
      def delay_auto_merge
        delay = config_entry.dig(:auto_merge, :delay)
        return unless delay

        log(:info, "Delaying auto merge for !#{iid} by #{delay} seconds")
        sleep(delay)
      end

      # Unsubscribe from merge request
      #
      # @return [void]
      def unsubscribe
        return unless config_entry[:unsubscribe_from_mr]

        gitlab.unsubscribe_from_merge_request(project.name, iid)
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to unsubscribe from merge request !#{iid}")
      end

      # Find closed merge request
      #
      # @return [Boolean]
      def closed_merge_request
        @closed_merge_request ||= gitlab.merge_requests(
          project.name,
          source_branch: gitlab_creator.branch_name,
          target_branch: pull_request_context.source.branch,
          state: "closed"
        ).last
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "Failed to fetch closed merge requests for branch #{gitlab_creator.branch_name}")
        nil
      end
    end
  end
end
# rubocop:enable Metrics/ClassLength
