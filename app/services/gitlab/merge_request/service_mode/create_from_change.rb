# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module ServiceMode
      module CreateFromChange
        private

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
