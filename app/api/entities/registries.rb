# frozen_string_literal: true

module Entities
  class Registries < Grape::Entity
    expose :registries, documentation: { type: "Hash" } do |entity, _options|
      entity.registries.deep_dup.transform_values { |registry| registry.except(*::Registries::AUTH_FIELDS) }
    end

    # Example response used by Swagger
    #
    # @return [Hash]
    def self.example_response
      {
        :"docker-gitlab" => {
          type: "docker-registry",
          url: "registry.gitlab.com",
          username: "dependabot-bot",
          password: "${{DOCKER_PASSWORD}}"
        }
      }
    end
  end
end
