# frozen_string_literal: true

require "httparty"

module Support
  class Smocker
    include HTTParty

    base_uri "http://#{ENV['MOCK_HOST']}:8081"

    # Reset mock session
    #
    # @return [Hash]
    def reset
      resp = self.class.post("/reset")
      response(resp)
    end

    # Verify mock calls
    #
    # @return [Hash]
    def verify
      resp = self.class.post("/sessions/verify")
      response(resp)
    end

    # Add mock definitions
    #
    # @param [String] mocks
    # @return [Hash]
    def add(definition_yml)
      return if definition_yml.blank?

      resp = self.class.post("/mocks", body: definition_yml, headers: { "content-type" => "application/x-yaml" })
      response(resp)
    end

    private

    # Parse mock response
    #
    # @param [Response] resp
    # @return [Hash]
    def response(resp)
      body = JSON.parse(resp.body, symbolize_names: true)
      raise("Invalid call to mock server, code: #{resp.code}, body: #{body}") if resp.code != 200

      body
    end
  end
end
