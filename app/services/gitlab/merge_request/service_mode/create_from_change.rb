# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module ServiceMode
      module CreateFromChange
        private

        def persist_merge_request!(gitlab_mr)
          @merge_request = ::MergeRequest.create!(merge_request_attributes(gitlab_mr))
        end

        # Do not execute delay if auto merge uses webhooks to automatically merge mrs
        #
        # @return [void]
        def delay_auto_merge
          return if AppConfig.integrated?

          super
        end
      end
    end
  end
end
