# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module Utils
      class CreationOptionsFetcher < ApplicationService
        CODEOWNERS = "codeowners"

        def initialize(project:, config_entry:, files:, auto_mergeable: false)
          @project = project
          @config_entry = config_entry
          @files = files
          @auto_mergeable = auto_mergeable
        end

        def call
          {
            custom_labels: config_entry[:custom_labels],
            branch_name_separator: config_entry[:branch_name_separator] || "/",
            branch_name_prefix: config_entry[:branch_name_prefix] || "dependabot",
            branch_name_max_length: config_entry[:branch_name_max_length],
            label_language: true,
            assignees: user_ids(config_entry[:assignees]),
            reviewers: reviewer_options,
            milestone: milestone_id,
            author_details: config_entry[:author_details],
            automerge_candidate: auto_mergeable
          }.compact
        end

        private

        attr_reader :project, :config_entry, :files, :auto_mergeable

        def reviewer_options
          {
            reviewers: reviewer_ids,
            approvers: approver_ids,
            group_approvers: group_approver_ids
          }.compact.presence
        end

        def reviewer_ids
          return codeowners.users if codeowners?(config_entry[:reviewers])

          user_ids(config_entry[:reviewers])
        end

        def approver_ids
          return codeowners.users if codeowners?(config_entry[:approvers])

          user_ids(config_entry[:approvers])
        end

        def group_approver_ids
          codeowners.groups if codeowners?(config_entry[:approvers])
        end

        def user_ids(usernames)
          Gitlab::UserFinder.find(usernames) if usernames.present? && !codeowners?(usernames)
        end

        def milestone_id
          Gitlab::MilestoneFinder.find(project, config_entry[:milestone]) if config_entry[:milestone].present?
        end

        def codeowners?(value)
          value == CODEOWNERS
        end

        def codeowners
          @codeowners ||= Gitlab::Codeowners::Resolver.call(
            updated_files: files,
            project: project,
            branch: config_entry[:branch]
          )
        end
      end
    end
  end
end
