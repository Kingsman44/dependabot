# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module ServiceMode
      module CreateFromChange
        private

        # In deploy mode mr is accepted async based on status of pipeline run
        # Revert to setting auto-merge if app is not integrated
        #
        # @return [void]
        def accept
          super unless AppConfig.integrated?
        end
      end
    end
  end
end
