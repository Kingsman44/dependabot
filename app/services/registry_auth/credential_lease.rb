# frozen_string_literal: true

module RegistryAuth
  class CredentialLease
    attr_reader :username, :access_token, :deadline_monotonic

    def initialize(response:, configured_username:, requested_at:, elapsed:, maximum_lifetime:, required_lifetime:,
                   safety_margin:)
      @username = response.username.presence || configured_username
      @access_token = response.access_token
      @deadline_monotonic = requested_at + response.expires_in - safety_margin
      validate!(response.expires_in, elapsed, maximum_lifetime, required_lifetime)
    end

    def basic_auth
      unless username.is_a?(String) && username.present?
        raise ExchangeError, "OIDC exchange response did not provide a usable username"
      end

      { "username" => username, "password" => access_token }
    end

    def token_auth
      { "token" => access_token }
    end

    def key_auth
      { "auth-key" => access_token }
    end

    def basic_token_auth
      credentials = basic_auth
      user = credentials.fetch("username")
      password = credentials.fetch("password")
      raise ExchangeError, "OIDC username cannot contain ':' for token authentication" if user.include?(":")

      { "token" => "#{user}:#{password}" }
    end

    def inspect
      "#<#{self.class.name} redacted>"
    end

    private

    def validate!(lifetime, elapsed, maximum_lifetime, required_lifetime)
      raise LeaseError, "OIDC token lifetime exceeds the configured profile maximum" if lifetime > maximum_lifetime
      return if lifetime - elapsed >= required_lifetime

      raise LeaseError, "OIDC token lifetime is too short for the configured updater run limit"
    end
  end
end
