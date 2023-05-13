# frozen_string_literal: true

module Update
  module Triggers
    module ServiceMode
      module DependencyUpdate
        def call
          create_update_run

          super
        ensure
          save_execution_details
        end

        private

        # Persist execution errors
        #
        # @return [void]
        def save_execution_details
          update_run.save_errors!(UpdateFailures.fetch)
          update_run.save_log_entries!(UpdateLogs.fetch)
        end
      end
    end
  end
end
