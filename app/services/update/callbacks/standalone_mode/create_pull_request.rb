# frozen_string_literal: true

require "dependabot/pull_request_creator/branch_namer"

module Update
  module Callbacks
    module StandaloneMode
      module CreatePullRequest
        private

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
      end
    end
  end
end
