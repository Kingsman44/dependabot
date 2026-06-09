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

        def updater_service_dependencies
          super.except("web")
        end
      end
    end
  end
end
