# frozen_string_literal: true

require "httparty"

module Support
  class Wiremock
    include HTTParty

    PATH = "/__admin"
    GIT_HEADERS = %w[gogs-git gogs-header].freeze

    base_uri ENV["MOCK_URL"]

    # Reset mock session
    #
    # @return [Hash]
    def reset
      resp = self.class.post("#{PATH}/mappings/reset")
      response(resp)
    end

    def unmatched_requests
      resp = self.class.get("#{PATH}/requests?unmatched=true")
      response(resp)[:requests]
    end

    def unmatched_mappings
      resp = self.class.get("#{PATH}/mappings/unmatched")
      response(resp)[:mappings].reject { |stub| GIT_HEADERS.include?(stub[:name]) }
    end

    # Add mock definitions
    #
    # @param [String] mocks
    # @return [Array<Hash>]
    def add(definition_yml)
      return if definition_yml.blank?

      stubs = YAML.safe_load(definition_yml, aliases: true).map do |stub|
        resp = self.class.post(
          "#{PATH}/mappings",
          body: stub.to_json,
          headers: { "Content-Type" => "application/json" }
        )

        { resp: response(resp), name: stub["name"] }
      end

      errors = stubs
               .select { |stub| stub[:resp].is_a?(StandardError) }
               .map { |stub| "name: #{stub[:name]}, err: #{stub[:resp].message}" }
               .join("\n")
      return stubs if errors.blank?

      raise "Invalid call to mock server, errors:\n#{errors}"
    end

    private

    # Parse mock response
    #
    # @param [Response] resp
    # @return [Hash]
    def response(resp)
      body = resp.body.blank? ? {} : JSON.parse(resp.body, symbolize_names: true)
      if [200, 201].exclude?(resp.code)
        return StandardError.new("Invalid call to mock server, code: #{resp.code}, body: #{body}")
      end

      body
    end

    # Array of stub definitions
    #
    # @param [String] yml
    # @return [Array]
    def stubs_array(yml)
      YAML.safe_load(yml, aliases: true)
    end
  end
end
