# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class Creator < ApplicationService
      include StandaloneModeConcern

      def initialize(mr_context:, run:)
        @mr_context = mr_context
        @run = run
      end

      # Create dependency update merge request
      #
      # @return [MergeRequest, nil] The created merge request or nil if not created
      def call
        return log(:info, "Dry run: skipping merge request creation") if DependabotConfig.dry_run?

        gitlab_mr = create_gitlab_merge_request

        log(:info, <<~MSG.strip)
          Created merge request !#{gitlab_mr.iid} for #{change.main_dependency} (#{change.previous_versions} -> #{change.current_versions})
        MSG

        close_superseded_merge_requests(gitlab_mr)
        persist_merge_request!(gitlab_mr).tap do
          run.record_pull_request!(merge_request, action: Update::MergeRequestResult::CREATED)

          add_severity_labels
          approve
          accept
          unsubscribe
        end
      end

      private

      attr_reader :run, :merge_request

      # Merge request context
      #
      # @return [Gitlab::MergeRequest::Context]
      attr_reader :mr_context

      delegate :iid, to: :merge_request
      delegate :project, :config_entry, :change, to: :mr_context

      # Persist merge request
      #
      # @param [Gitlab::ObjectifiedHash] gitlab_mr
      # @return [MergeRequest]
      def persist_merge_request!(gitlab_mr)
        @merge_request = ::MergeRequest.create!(merge_request_attributes(gitlab_mr))
      end

      # Mr auto-mergeable?
      #
      # @return [Boolean]
      def auto_mergeable?
        return @auto_mergeable if defined?(@auto_mergeable)

        @auto_mergeable = Utils::AutoMergeResolver.call(
          config_entry: config_entry,
          dependencies: mr_context.dependencies,
          vulnerable: mr_context.vulnerable?
        )
      end

      # Gitlab creator
      #
      # @return [Gitlab::MergeRequest::Creator]
      def gitlab_creator
        @gitlab_creator ||= pull_request_creator.send(:gitlab_creator)
      end

      # rubocop:disable Rails/SkipsModelValidations

      # Create a GitLab merge request
      #
      # @return [MergeRequest]
      def create_gitlab_merge_request
        updated = update_mr_budget!

        gitlab_creator.create || raise(
          CreationFailedError,
          "Failed to create update mr! Check if untracked mr for branch #{gitlab_creator.branch_name} exists!"
        )
      rescue StandardError
        run.increment!(:merge_request_budget, touch: true) if updated
        raise
      end

      # Update the merge request budget
      #
      # @return [Boolean, nil]
      def update_mr_budget!
        return if run.merge_request_budget.negative?
        raise LimitReached if run.merge_request_budget.zero?

        run.decrement!(:merge_request_budget, touch: true)
        true
      end
      # rubocop:enable Rails/SkipsModelValidations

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
          source: mr_context.source,
          base_commit: change.base_commit_sha,
          dependencies: mr_context.dependencies,
          files: mr_context.dependency_files,
          credentials: Credentials.call(project.gitlab_access_token, metadata: false),
          github_redirection_service: "github.com",
          dependency_group: DependencyGroup.build(change: change, config_entry: config_entry),
          vulnerabilities_fixed: mr_context.fixed_vulnerabilities,
          **PrMessageOptions.build(
            change: change,
            config_entry: config_entry,
            vulnerable: mr_context.vulnerable?,
            production: mr_context.production?
          ),
          **Utils::CreationOptionsFetcher.call(
            project: project,
            config_entry: config_entry,
            files: mr_context.dependency_files,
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
          changed_directories: change.changed_directories,
          state: "opened",
          auto_merge: auto_mergeable?,
          squash: squash?,
          security_update: run.security_updates_only,
          config_name: config_entry[:name],
          vulnerabilities: mr_context.vulnerabilities,
          update_from: change.previous_versions,
          update_to: change.current_versions,
          main_dependency: change.main_dependency,
          branch: gitlab_creator.branch_name,
          target_branch: mr_context.source.branch,
          commit_message: gitlab_creator.commit_message,
          dependency_group_name: change.dependency_group_name,
          dependency_changes: change.dependencies
        }
      end

      # Close superseded merge request
      #
      # @return [void]
      def close_superseded_merge_requests(gitlab_mr)
        Gitlab::MergeRequest::SupersededCloser.call(
          project: project,
          config_entry: config_entry,
          change: change,
          job: run.job,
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
          vulnerabilities: mr_context.vulnerabilities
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
    end
  end
end
