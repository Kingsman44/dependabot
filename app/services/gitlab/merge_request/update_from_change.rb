# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class UpdateFromChange < ApplicationService
      def initialize(project:, config_entry:, change:, run:)
        @project = project
        @config_entry = config_entry
        @change = change
        @run = run
      end

      def call
        pull_request_updater.update

        merge_request.tap do |mr|
          mr.update!(commit_message: change.commit_message, dependency_changes: dependency_changes(mr))
          run.record_pull_request!(mr)
        end
      end

      private

      attr_reader :project, :config_entry, :change, :run

      def pull_request_updater
        Dependabot::PullRequestUpdater.new(
          credentials: Credentials.call(project.gitlab_access_token, metadata: false),
          source: source,
          base_commit: change.base_commit_sha,
          old_commit: merge_request.commit_message,
          pull_request_number: merge_request.iid,
          files: files,
          provider_metadata: { target_project_id: merge_request.project_id }
        )
      end

      def merge_request
        @merge_request ||= find_merge_request || raise(ApiError, "Merge request not found")
      end

      def find_merge_request
        relation = project.merge_requests.where(update_job_id: run.job.id, state: "opened")
        return relation.find_by(dependency_group_name: change.dependency_group_name) if change.grouped?

        relation.find_by(main_dependency: change.main_dependency)
      end

      def files
        change.updated_dependency_files.map do |file|
          Dependabot::DependencyFile.new(
            name: file.fetch("name"), content: file["content"], directory: file.fetch("directory", "/")
          )
        end
      end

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

      def dependency_changes(merge_request)
        change.dependencies.presence || merge_request.dependency_changes
      end
    end
  end
end
