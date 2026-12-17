# frozen_string_literal: true

module RegistryAuth
  class Error < StandardError; end
  class ConfigurationError < Error; end
  class AuthorizationError < Error; end
  class ExchangeError < Error; end
  class LeaseError < Error; end
  class TokenSourceError < Error; end
  class UnsupportedModeError < Error; end

  class ExchangeResponse
    attr_reader :access_token, :expires_in, :username

    def initialize(access_token:, expires_in:, username: nil)
      @access_token = access_token
      @expires_in = expires_in
      @username = username
    end

    def inspect
      "#<#{self.class.name} access_token=[REDACTED]>"
    end
  end
end
