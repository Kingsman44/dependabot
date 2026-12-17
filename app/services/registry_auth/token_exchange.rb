# frozen_string_literal: true

module RegistryAuth
  class TokenExchange < ApplicationService
    PROVIDERS = { "jfrog" => JfrogExchange }.freeze

    def self.provider_for(profile)
      PROVIDERS.fetch(profile.fetch("provider", "jfrog")) do
        raise ConfigurationError, "has an unsupported token-exchange provider"
      end
    end

    def initialize(profile:, subject_token:)
      @profile = profile
      @subject_token = subject_token
    end

    def call
      self.class.provider_for(profile).call(profile: profile, subject_token: subject_token)
    end

    def inspect
      "#<#{self.class.name} subject_token=[REDACTED]>"
    end

    private

    attr_reader :profile, :subject_token
  end
end
