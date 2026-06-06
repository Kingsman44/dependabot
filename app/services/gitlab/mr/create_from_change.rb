# frozen_string_literal: true

module Gitlab
  module Mr
    class CreateFromChange < ApplicationService
      def initialize(project:, config_entry:, change:, run:)
        @project = project
        @config_entry = config_entry
        @change = change
        @run = run
      end

      def call
        @gitlab_creator = pull_request_creator.send(:gitlab_creator)
        persist_mr(gitlab_creator.create).tap do |merge_request|
          approve(merge_request)
          accept(merge_request)
          unsubscribe(merge_request)
          Updater::RunStore.instance.record_pull_request(run, merge_request)
        end
      end

      private

      attr_reader :project, :config_entry, :change, :run, :gitlab_creator

      def pull_request_creator
        Dependabot::PullRequestCreator.new(
          source: source,
          base_commit: change.base_commit_sha,
          dependencies: dependencies,
          files: files,
          credentials: Credentials.call(project.gitlab_access_token, with_secrets: true),
          github_redirection_service: "github.com",
          pr_message_footer: nil,
          automerge_candidate: false,
          vulnerabilities_fixed: {},
          provider_metadata: { target_project_id: nil }
        )
      end

      def persist_mr(gitlab_mr)
        ::MergeRequest.create!(
          project: project, job: run.job, id: gitlab_mr.id, iid: gitlab_mr.iid, web_url: gitlab_mr.web_url,
          package_ecosystem: config_entry[:package_ecosystem], directory: config_entry[:directory], state: "opened",
          update_from: change.previous_versions, update_to: change.current_versions,
          main_dependency: change.main_dependency, branch: gitlab_creator.branch_name, target_branch: source.branch,
          commit_message: gitlab_creator.commit_message,
          target_project_id: gitlab_mr.project_id, dependency_file_dir: change.directory,
          dependency_group_name: change.dependency_group_name, dependency_changes: change.dependencies
        )
      end

      def approve(merge_request)
        return unless config_entry[:auto_approve]

        gitlab.approve_merge_request(merge_request.target_project_id || project.name, merge_request.iid)
      end

      def accept(merge_request)
        return unless config_entry[:auto_merge]

        gitlab.accept_merge_request(
          merge_request.target_project_id || project.name,
          merge_request.iid,
          merge_when_pipeline_succeeds: true,
          squash: config_entry.dig(:auto_merge, :squash) || false
        )
      end

      def unsubscribe(merge_request)
        return unless config_entry[:unsubscribe_from_mr]

        gitlab.unsubscribe_from_merge_request(merge_request.target_project_id || project.name, merge_request.iid)
      end

      def dependencies
        change.dependencies.map do |dependency|
          Dependabot::Dependency.new(
            name: dependency.fetch("name"), package_manager: config_entry.fetch(:package_manager),
            version: dependency["version"],
            previous_version: dependency["previous_version"],
            requirements: requirements(dependency, "requirements"),
            previous_requirements: requirements(dependency, "previous_requirements")
          )
        end
      end

      def files
        change.updated_dependency_files.map do |file|
          Dependabot::DependencyFile.new(
            name: file.fetch("name"), content: file["content"], directory: file.fetch("directory", "/"),
            type: file.fetch("type", "file"), support_file: file.fetch("support_file", false),
            content_encoding: file.fetch("content_encoding", "utf-8"), deleted: file.fetch("deleted", false),
            operation: file.fetch("operation", "update")
          )
        end
      end

      def requirements(dependency, key)
        Array(dependency[key]).map(&:deep_symbolize_keys)
      end

      def source
        Dependabot::Source.new(
          provider: "gitlab", hostname: AppConfig.gitlab_url.host, api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
          repo: project.name, directory: config_entry[:directory], branch: config_entry[:branch]
        )
      end
    end
  end
end
