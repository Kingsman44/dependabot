# frozen_string_literal: true

require "json"
require "net/http"
require "openssl"
require "uri"

module RegistryAuth
  class JfrogExchange < ApplicationService
    PROFILE_KEYS = %w[jfrog_url provider_name identity_mapping_name].freeze
    REQUIRED_PROFILE_KEYS = %w[jfrog_url provider_name].freeze
    ENDPOINT_PATH = "/access/api/v1/oidc/token"
    HTTP_OPTIONS = {
      use_ssl: true, verify_mode: OpenSSL::SSL::VERIFY_PEER, open_timeout: 5, read_timeout: 15, write_timeout: 15
    }.freeze

    # Validate settings before an assertion is read or exchanged.
    #
    # @param profile [Hash<String, Object>]
    # @return [void]
    def self.validate_profile!(profile)
      raise ConfigurationError, "must use a trusted HTTPS JFrog URL" unless UrlScope.new(profile["jfrog_url"]).valid?
      unless profile["provider_name"].is_a?(String) && profile["provider_name"].present?
        raise ConfigurationError, "has an invalid provider_name"
      end

      mapping = profile["identity_mapping_name"]
      return if mapping.nil? || (mapping.is_a?(String) && mapping.present?)

      raise ConfigurationError, "has an invalid identity_mapping_name"
    end

    def initialize(profile:, subject_token:)
      @base_url = profile.fetch("jfrog_url")
      @provider_name = profile.fetch("provider_name")
      @subject_token = subject_token
      @identity_mapping_name = profile["identity_mapping_name"]
    end

    def inspect
      "#<#{self.class.name} subject_token=[REDACTED]>"
    end

    def call
      response = post_exchange
      validate_response(response)
    rescue Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, SocketError, OpenSSL::SSL::SSLError,
           Errno::ECONNREFUSED, Errno::ECONNRESET, Errno::EHOSTUNREACH, Errno::ENETUNREACH, EOFError
      raise ExchangeError, "JFrog OIDC token exchange could not be completed"
    end

    private

    attr_reader :base_url, :provider_name, :subject_token, :identity_mapping_name

    def post_exchange
      base = base_url.chomp("/")
      uri = URI.join("#{base}/", ENDPOINT_PATH.delete_prefix("/"))
      raise ConfigurationError, "JFrog OIDC exchange URL must use HTTPS" unless uri.is_a?(URI::HTTPS)

      request = Net::HTTP::Post.new(uri)
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(exchange_payload)

      Net::HTTP.start(uri.host, uri.port, **HTTP_OPTIONS) do |http|
        http.request(request)
      end
    rescue URI::InvalidURIError
      raise ConfigurationError, "JFrog OIDC exchange URL is invalid"
    end

    def exchange_payload
      payload = {
        grant_type: "urn:ietf:params:oauth:grant-type:token-exchange",
        subject_token_type: "urn:ietf:params:oauth:token-type:id_token",
        subject_token: subject_token,
        provider_name: provider_name
      }
      payload[:identity_mapping_name] = identity_mapping_name if identity_mapping_name.present?
      payload
    end

    def validate_response(response)
      unless response.is_a?(Net::HTTPSuccess)
        raise ExchangeError, "JFrog OIDC token exchange failed with HTTP #{response.code}"
      end

      parse_response(response.body)
    end

    def parse_response(body)
      result = JSON.parse(body)
      raise ExchangeError, "JFrog OIDC response was not a JSON object" unless result.is_a?(Hash)

      token = result["access_token"]
      unless token.is_a?(String) && token.present?
        raise ExchangeError, "JFrog OIDC response did not contain an access token"
      end

      ExchangeResponse.new(
        access_token: token,
        expires_in: parse_lifetime(result["expires_in"]),
        username: result["username"]
      )
    rescue JSON::ParserError
      raise ExchangeError, "JFrog OIDC response was not valid JSON"
    end

    def parse_lifetime(value)
      lifetime = value.is_a?(Integer) ? value : Integer(value, 10)
      raise ExchangeError, "JFrog OIDC response contained an invalid token lifetime" unless lifetime.positive?

      lifetime
    rescue ArgumentError, TypeError
      raise ExchangeError, "JFrog OIDC response did not contain a valid token lifetime"
    end
  end
end
