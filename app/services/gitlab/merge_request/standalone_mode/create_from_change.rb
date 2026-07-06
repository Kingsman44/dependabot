# frozen_string_literal: true

module Gitlab
  module MergeRequest
    module StandaloneMode
      module CreateFromChange
        private

        # @return [void]
        def accept
          return unless auto_mergeable?

          delay_auto_merge
          config_entry.dig(:auto_merge, :merge_train) ? add_to_merge_train : merge
        rescue Gitlab::Error::Error => e
          log_error(e, message_prefix: "Failed to accept merge request !#{iid}")
        end
      end
    end
  end
end
