# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module Utils
      class CreationOptions < ApplicationService
        CODEOWNERS = "codeowners"

        def initialize(project:, config_entry:, files:, auto_mergeable: false, vulnerable: false, production: false)
          @project = project
          @config_entry = config_entry
          @files = files
          @auto_mergeable = auto_mergeable
          @vulnerable = vulnerable
          @production = production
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
            commit_message_options: commit_message_options,
            author_details: config_entry[:author_details],
            automerge_candidate: auto_mergeable,
            provider_metadata: provider_metadata
          }.compact
        end

        private

        attr_reader :project, :config_entry, :files, :auto_mergeable, :vulnerable, :production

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

        def commit_message_options
          options = (config_entry[:commit_message_options] || {}).dup
          trailers_security = options.delete(:trailers_security)
          trailers_development = options.delete(:trailers_development)

          return options.merge(trailers: trailers_security) if vulnerable && trailers_security
          return options.merge(trailers: trailers_development) if !production && trailers_development

          options
        end

        def provider_metadata
          { target_project_id: target_project_id }
        end

        def target_project_id
          project.forked_from_id if config_entry[:fork]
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
