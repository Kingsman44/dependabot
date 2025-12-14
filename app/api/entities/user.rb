# frozen_string_literal: true

module Entities
  class User < Grape::Entity
    expose :username, documentation: { type: String, desc: "Username of registered user" }
    expose :role, documentation: { type: String, desc: "Role of registered user: #{::User::ROLES}" }

    # Example response
    #
    # @return [Hash]
    def self.example_response
      { username: "user", role: "viewer" }
    end
  end
end
