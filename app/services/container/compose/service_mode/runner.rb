# frozen_string_literal: true

module Container
  module Compose
    module ServiceMode
      module Runner
        private

        # Compose services for service mode updater execution
        #
        # @return [Hash]
        def services
          { "updater" => updater_service }
        end

        # Preserve service mode updater-only compose behavior
        #
        # @param service [Hash]
        # @return [Hash]
        def standalone_updater_service(service)
          service
        end
      end
    end
  end
end
