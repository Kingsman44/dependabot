# frozen_string_literal: true

module RegistryAuth
  class FileTokenSource < ApplicationService
    MAX_TOKEN_SIZE = 65_536

    # Preserve existing profiles without permitting ambiguous assertion sources.
    #
    # @param profile [Hash<String, Object>]
    # @return [String]
    def self.path_for(profile)
      if profile.key?("token_file") && profile.key?("service_account_token_file")
        raise ConfigurationError, "must not configure both token_file and service_account_token_file"
      end

      path = profile.fetch("token_file") { profile["service_account_token_file"] }
      raise ConfigurationError, "token file path must be absolute" unless path.is_a?(String) && path.start_with?("/")

      path
    end

    def initialize(path:)
      @path = path
    end

    def call
      token = File.open(path, "rb") { |file| file.read(MAX_TOKEN_SIZE + 1) }
      validate_token(token)
    rescue Errno::ENOENT, Errno::EACCES, Errno::EISDIR, Errno::ENOTDIR, IOError
      raise TokenSourceError, "OIDC assertion token file is unavailable or unreadable"
    end

    private

    attr_reader :path

    def validate_token(token)
      token = token.to_s.force_encoding(Encoding::UTF_8)
      unless token.valid_encoding? && token.bytesize <= MAX_TOKEN_SIZE && token.strip.present?
        raise TokenSourceError, "OIDC assertion token is empty, too large, or invalid UTF-8"
      end

      token.strip
    end
  end
end
