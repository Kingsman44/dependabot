# frozen_string_literal: true

module Entities
  class Project < Grape::Entity
    expose :id, documentation: { type: Integer, desc: "Project ID" } do |project, _options|
      project.project_id
    end
    expose :name, documentation: { type: String, desc: "Project full path" }
    expose :forked_from_id, documentation: { type: Integer, desc: "Forked from project ID" }
    expose :forked_from_name, documentation: { type: String, desc: "Forked from project full path" }
    expose :webhook_id, documentation: { type: Integer, desc: "Project webhook ID" }
    expose :web_url, documentation: { type: String, desc: "Project web URL" }
    expose :configuration, using: Entities::Configuration

    # Example response hash
    #
    # @return [Hash]
    def self.example_response
      {
        id: 1,
        name: "foo/bar",
        forked_from_id: 2,
        forked_from_name: nil,
        webhook_id: 3,
        web_url: "https://gitlab.com/foo/bar",
        configuration: Entities::Configuration.example_response
      }
    end
  end
end
