# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class CreateFromChange < ApplicationService
      include ServiceModeConcern

      def initialize(project:, config_entry:, change:, run:)
        @project = project
        @config_entry = config_entry
        @change = change
        @run = run
      end

      def call
        return if DependabotConfig.dry_run?
        return if closed_merge_request_exists?

        gitlab_mr = gitlab_creator.create
        return unless gitlab_mr

        merge_request_record(gitlab_mr).tap do |merge_request|
          add_severity_labels(merge_request)
          approve(merge_request)
          accept(merge_request)
          unsubscribe(merge_request)

          Updater::RunStore.instance.record_pull_request(run, merge_request)
        end
      end

      private

      attr_reader :project, :config_entry, :change, :run

      def pull_request_context
        @pull_request_context ||= Gitlab::MergeRequest::PullRequestContext.new(
          project: project,
          config_entry: config_entry,
          change: change
        )
      end

      def vulnerability_context
        @vulnerability_context ||= Gitlab::MergeRequest::VulnerabilityContext.new(
          config_entry: config_entry,
          dependencies: pull_request_context.dependencies
        )
      end

      def auto_mergeable?
        return @auto_mergeable if defined?(@auto_mergeable)

        @auto_mergeable = Gitlab::MergeRequest::Utils::AutoMergeResolver.call(
          config_entry: config_entry,
          dependencies: pull_request_context.dependencies,
          vulnerable: vulnerability_context.vulnerable?
        )
      end

      def gitlab_creator
        @gitlab_creator ||= pull_request_creator.send(:gitlab_creator)
      end

      def pull_request_creator
        Dependabot::PullRequestCreator.new(
          source: pull_request_context.source,
          base_commit: change.base_commit_sha,
          dependencies: pull_request_context.dependencies,
          files: pull_request_context.dependency_files,
          credentials: Credentials.call(project.gitlab_access_token, with_secrets: true),
          github_redirection_service: "github.com",
          vulnerabilities_fixed: vulnerability_context.fixed_vulnerabilities,
          message: Dependabot::PullRequestCreator::Message.new(
            commit_message: change.commit_message,
            pr_name: change.pr_title,
            pr_message: [change.pr_body, message_footer].compact.join("\n\n")
          ),
          **Gitlab::MergeRequest::Utils::CreationOptions.call(
            project: project,
            config_entry: config_entry,
            files: pull_request_context.dependency_files,
            auto_mergeable: auto_mergeable?,
            vulnerable: vulnerability_context.vulnerable?,
            production: pull_request_context.production?
          )
        )
      end

      def merge_request_record(gitlab_mr)
        ::MergeRequest.new(merge_request_attributes(gitlab_mr))
      end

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
          config_name: config_entry[:name],
          vulnerabilities: vulnerability_context.vulnerabilities,
          update_from: change.previous_versions,
          update_to: change.current_versions,
          main_dependency: change.main_dependency,
          branch: gitlab_creator.branch_name,
          target_branch: pull_request_context.source.branch,
          commit_message: gitlab_creator.commit_message,
          target_project_id: gitlab_mr.project_id,
          dependency_file_dir: change.directory,
          dependency_group_name: change.dependency_group_name,
          dependency_changes: change.dependencies
        }
      end

      def add_severity_labels(merge_request)
        Gitlab::MergeRequest::Utils::SeverityLabeler.call(
          project: project,
          merge_request: merge_request,
          vulnerabilities: vulnerability_context.vulnerabilities
        )
      end

      def approve(merge_request)
        return unless config_entry[:auto_approve]

        gitlab.approve_merge_request(merge_request.target_project_id || project.name, merge_request.iid)
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "  failed to approve merge request")
      end

      def accept(merge_request)
        return unless auto_mergeable?

        delay_auto_merge
        return add_to_merge_train(merge_request) if config_entry.dig(:auto_merge, :merge_train)

        gitlab.accept_merge_request(
          merge_request.target_project_id || project.name,
          merge_request.iid,
          merge_when_pipeline_succeeds: true,
          squash: auto_merge_squash
        )
      end

      def add_to_merge_train(merge_request)
        gitlab.add_merge_request_to_merge_train(
          merge_request.target_project_id || project.name,
          merge_request.iid,
          when_pipeline_succeeds: true,
          squash: auto_merge_squash
        )
      end

      def delay_auto_merge
        delay = config_entry.dig(:auto_merge, :delay)
        sleep(delay) if delay
      end

      def unsubscribe(merge_request)
        return unless config_entry[:unsubscribe_from_mr]

        gitlab.unsubscribe_from_merge_request(merge_request.target_project_id || project.name, merge_request.iid)
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "  failed to unsubscribe from merge request")
      end

      def closed_merge_request_exists?
        gitlab.merge_requests(
          target_project_id || project.name,
          source_branch: gitlab_creator.branch_name,
          target_branch: pull_request_context.source.branch,
          state: "closed"
        ).any?
      rescue Gitlab::Error::Error => e
        log_error(e, message_prefix: "  failed to check closed merge requests")
        false
      end

      def target_project_id
        project.forked_from_id if config_entry[:fork]
      end

      def message_footer; end

      def squash?
        auto_mergeable? && !auto_merge_squash.nil?
      end

      def auto_merge_squash
        config_entry.dig(:auto_merge, :squash)
      end
    end
  end
end
