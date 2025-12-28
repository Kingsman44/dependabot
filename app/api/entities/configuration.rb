# frozen_string_literal: true

module Entities
  class Configuration < Grape::Entity
    expose :forked,
           documentation: { type: "Boolean", desc: "Forked project" }
    expose :updates,
           documentation: { type: "Array", desc: "Array of configuration updates" },
           unless: ->(config, _options) { config.updates.empty? }
    expose :registries,
           using: Entities::Registries,
           unless: ->(config, _options) { config.registries.empty? }

    # Example response used by Swagger
    #
    # @return [Hash]
    def self.example_response
      {
        updates: [
          {
            package_manager: "docker",
            package_ecosystem: "docker",
            directory: "/docker",
            registries: "*",
            open_merge_requests_limit: 5,
            open_security_merge_requests_limit: 10,
            updater_options: {},
            reject_external_code: true,
            branch_name_prefix: "dependabot",
            branch_name_separator: "-",
            allow: [
              {
                dependency_type: "direct"
              }
            ],
            ignore: [],
            cron: "23 16 * * * UTC",
            rebase_strategy: {
              strategy: "auto"
            },
            vulnerability_alerts: {
              enabled: true,
              confidential: true
            }
          }
        ],
        registries: Entities::Registries.example_response,
        forked: false
      }
    end
  end
end
