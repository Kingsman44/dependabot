# frozen_string_literal: true

require "dependabot/updater/builder_context/service_context"
require "dependabot/updater/builder_context/standalone_context"

module Dependabot
  module Updater
    module BuilderContext
      module_function

      # @return [ServiceContext, StandaloneContext]
      def from_env
        return ServiceContext.new(run_id: ENV.fetch("DEPENDABOT_JOB_ID")) if ENV["DEPENDABOT_JOB_ID"].present?

        StandaloneContext.new(
          project_name: ENV.fetch("BUILDER_PROJECT_NAME"),
          package_ecosystem: ENV.fetch("BUILDER_PACKAGE_ECOSYSTEM"),
          directory: ENV["BUILDER_DIRECTORY"],
          config_name: ENV["BUILDER_CONFIG_NAME"]
        )
      end
    end
  end
end
