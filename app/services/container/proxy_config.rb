# frozen_string_literal: true

module Container
  class ProxyConfig < ApplicationService
    # Assemble JSON configuration for the dependabot proxy container
    #
    # @param [Array<Dependabot::Credential>] credentials full credentials with secrets
    # @param [Array<Dependabot::Credential>] registries full registry credentials with secrets
    # @param [String] ca_cert PEM-encoded CA certificate
    # @param [String] ca_key PEM-encoded CA private key
    def initialize(credentials:, registries:, ca_cert:, ca_key:)
      @credentials = credentials
      @registries = registries
      @ca_cert = ca_cert
      @ca_key = ca_key
    end

    # @return [String] pretty-printed JSON config for the proxy
    def call
      JSON.pretty_generate(
        all_credentials: all_credentials,
        ca: { cert: ca_cert, key: ca_key }
      )
    end

    private

    attr_reader :credentials, :registries, :ca_cert, :ca_key

    # @return [Array<Hash>]
    def all_credentials
      (credentials + registries).map(&:to_h)
    end
  end
end
