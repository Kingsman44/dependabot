# frozen_string_literal: true

require "dependabot/pull_request_creator/branch_namer"

module Update
  module Callbacks
    module StandaloneMode
      module CreatePullRequest
        private

        # Standalone storage is ephemeral, so cross-execution identity must come from GitLab.
        def find_mr_by_branch
          gitlab.merge_requests(
            project.name,
            source_branch: branch_name,
            target_branch: mr_context.source.branch,
            state: "all"
          ).first
        end

        # Mr created by security update run
        #
        # @return [Boolean]
        def security_update_mr?
          existing_merge_request.title.include?("[Security]")
        end

        # Skip mr update if it already exists
        #
        # If main update run fixes vulnerability, it will be persisted in sqlite database but security run will
        #   attempt to update the same MR because it has all the attributes of security update mr
        #
        # @return [Boolean]
        def skip_mr_update?
          return true if run.job.merge_requests.find_by(id: existing_merge_request.id)

          super
        end
      end
    end
  end
end
