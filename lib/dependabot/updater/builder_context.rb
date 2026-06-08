# frozen_string_literal: true

require "dependabot/updater/builder_context/service_context"
require "dependabot/updater/builder_context/standalone_context"

module Dependabot
  module Updater
    module BuilderContext
      module_function

      # @return [ServiceContext, StandaloneContext]
      def from_env
        return standalone_context if ENV["STANDALONE_PROJECT_NAME"].present? &&
                                     ENV["STANDALONE_PACKAGE_ECOSYSTEM"].present?

        ServiceContext.new(run_id: ENV.fetch("DEPENDABOT_JOB_ID"))
      end

      # @return [StandaloneContext]
      def standalone_context
        StandaloneContext.new(
          project_name: ENV.fetch("STANDALONE_PROJECT_NAME"),
          package_ecosystem: ENV.fetch("STANDALONE_PACKAGE_ECOSYSTEM"),
          directory: ENV["STANDALONE_DIRECTORY"],
          config_name: ENV["STANDALONE_CONFIG_NAME"]
        )
      end
    end
  end
end
