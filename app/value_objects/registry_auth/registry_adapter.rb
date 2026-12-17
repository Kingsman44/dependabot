# frozen_string_literal: true

require "uri"

module RegistryAuth
  class RegistryAdapter
    TYPES = {
      "maven_repository" => "maven-repository",
      "npm_registry" => "npm-registry",
      "nuget_feed" => "nuget-feed",
      "rubygems_server" => "rubygems-server",
      "python_index" => "python-index",
      "composer_repository" => "composer-repository",
      "docker_registry" => "docker-registry",
      "terraform_registry" => "terraform-registry",
      "git_source" => "git",
      "hex_repository" => "hex-repository"
    }.freeze
    URL_FIELDS = {
      "maven_repository" => "url",
      "npm_registry" => "oidc-url",
      "nuget_feed" => "url",
      "rubygems_server" => "host",
      "python_index" => "index-url",
      "composer_repository" => "registry",
      "docker_registry" => "oidc-url",
      "terraform_registry" => "oidc-url",
      "git_source" => "oidc-url",
      "hex_repository" => "url"
    }.freeze
    NORMALIZED_URL_FIELDS = {
      "npm_registry" => "registry",
      "docker_registry" => "registry",
      "terraform_registry" => "host",
      "git_source" => "host"
    }.freeze
    AUTH_METHODS = {
      "npm_registry" => :token_auth,
      "terraform_registry" => :token_auth,
      "rubygems_server" => :basic_token_auth,
      "python_index" => :basic_token_auth,
      "hex_repository" => :key_auth
    }.freeze

    def initialize(registry)
      @registry = registry
    end

    # Return the authorization URL after checking the normalized credential destination.
    #
    # @return [String, nil]
    def url
      field = URL_FIELDS[type]
      value = registry[field]
      return value unless field == "oidc-url"
      return unless value.is_a?(String) && value.start_with?("https://")
      return unless registry[NORMALIZED_URL_FIELDS[type]] == normalized_location(value)
      return if public_npm?(value)

      value
    rescue URI::InvalidURIError
      nil
    end

    # Adapt an exchanged lease to the existing proxy credential contract.
    #
    # @param [RegistryAuth::CredentialLease] lease
    # @return [Hash]
    def credentials(lease)
      auth = lease.public_send(AUTH_METHODS.fetch(type, :basic_auth))
      # The proxy's host-only fallback cannot match Terraform registry paths.
      auth["url"] = url if type == "terraform_registry"
      auth
    end

    private

    attr_reader :registry

    def type
      registry["type"]
    end

    def normalized_location(value)
      type == "git_source" ? URI.parse(value).host&.downcase : value.delete_prefix("https://")
    end

    def public_npm?(value)
      type == "npm_registry" && URI.parse(value).host&.downcase == "registry.npmjs.org"
    end
  end
end
