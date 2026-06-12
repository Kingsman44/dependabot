# frozen_string_literal: true

module Entities
  class Project < Grape::Entity
    expose :id, documentation: { type: Integer, desc: "Project ID" }
    expose :name, documentation: { type: String, desc: "Project full path" }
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
        webhook_id: 3,
        web_url: "https://gitlab.com/foo/bar",
        configuration: Entities::Configuration.example_response
      }
    end
  end
end
