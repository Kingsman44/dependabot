# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module StandaloneMode
      module Updater
        # No-op for standalone mode
        #
        # @return [MergeRequest]
        def record_affected_mr!; end
      end
    end
  end
end
