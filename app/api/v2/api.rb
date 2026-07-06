# frozen_string_literal: true

module V2
  class API < Grape::API
    prefix "api"

    version "v2", using: :path

    mount Hooks::Project
    mount Hooks::System

    mount NotifyRelease
    mount Projects
    mount Users
    mount MergeRequests
    mount UpdateJobs

    if ENV["GENERATE_SWAGGER_DOCS"]
      add_swagger_documentation(
        models: [
          Entities::Project,
          Entities::Configuration,
          Entities::Registries,
          Entities::User,
          Entities::MergeRequest
        ]
      )
    end
  end
end
