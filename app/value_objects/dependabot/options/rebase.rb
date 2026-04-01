# frozen_string_literal: true

module Dependabot
  module Options
    # Rebase related options
    #
    class Rebase < OptionsBase
      include OptionsHelper

      AUTO = "auto"
      NONE = "none"
      ALL = "all"

      # Transform rebase options
      #
      # @return [Hash]
      def transform
        strategy = opts[:"rebase-strategy"] || AUTO
        return { rebase_strategy: { strategy: strategy } } if strategy.is_a?(String)

        {
          rebase_strategy: {
            strategy: strategy[:strategy] || AUTO,
            on_approval: strategy[:"on-approval"],
            on_failed_pipeline: strategy[:"on-failed-pipeline"],
            with_assignee: strategy[:"with-assignee"]
          }
        }
      end
    end
  end
end
