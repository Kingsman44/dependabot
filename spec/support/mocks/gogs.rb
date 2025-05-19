# frozen_string_literal: true

require "httparty"

module Support
  class Gogs
    include HTTParty

    DEFAULT_NAMESPACE = "root"

    base_uri ENV["MOCK_URL"]

    # Create git repository
    #
    # @return [String]
    def create_git_repo(name)
      resp = self.class.post(
        "/api/v1/user/repos",
        # root user token is baked in gogs image: https://gitlab.com/dependabot-gitlab/ci-images/-/blob/main/lib/gogs/Dockerfile?ref_type=heads
        headers: {
          "Content-Type" => "application/json",
          "Authorization" => "token 149f5d3c282198a31d3e65a1fa4c1e19085d7930",
          "X-Gogs-Event" => "true"
        },
        body: {
          name: name.gsub("#{DEFAULT_NAMESPACE}/", ""),
          auto_init: true,
          readme: "Default"
        }.to_json
      )
      validate_response!(resp)

      "#{uri.scheme}://root:root@#{uri.host}:#{uri.port}/#{name}.git"
    end

    private

    # Parse response
    #
    # @param [Response] resp
    # @return [Hash]
    def validate_response!(resp)
      raise("Request to gogs server failed, code: #{resp.code}, body: #{resp.body}") if [200, 201].exclude?(resp.code)
    end

    # Mock uri
    #
    # @return [URI]
    def uri
      @uri ||= URI.parse(self.class.base_uri)
    end
  end
end
