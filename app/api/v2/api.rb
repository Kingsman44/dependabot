# frozen_string_literal: true

module V2
  class API < Grape::API
    prefix "api"

    version "v2", using: :path

    mount Hooks::Project
    mount Hooks::System
    mount NotifyRelease
    mount Projects

    add_swagger_documentation(
      hide_documentation_path: true,
      models: [
        Project::Entity,
        Configuration::Entity,
        Registries::Entity
      ]
    )
  end
end
