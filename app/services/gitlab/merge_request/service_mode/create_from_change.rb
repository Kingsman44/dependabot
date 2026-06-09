# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module ServiceMode
      module CreateFromChange
        private

        def closed_merge_request_exists?
          project.merge_requests.exists?(
            branch: gitlab_creator.branch_name,
            target_branch: pull_request_context.source.branch,
            state: "closed"
          )
        end

        def persist_merge_request!(gitlab_mr)
          @merge_request = ::MergeRequest.create!(merge_request_attributes(gitlab_mr))
        end

        def message_footer
          return unless AppConfig.integrated?

          <<~MSG
            ---

            <details>
            <summary>Dependabot commands</summary>
            <br />
            You can trigger Dependabot actions by commenting on this MR

            - `#{AppConfig.commands_prefix} recreate` will recreate this MR rewriting all the manual changes and resolving conflicts

            </details>
          MSG
        end
      end
    end
  end
end
