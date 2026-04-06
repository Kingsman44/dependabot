# frozen_string_literal: true

module Container
  # Filters environment variables from compose template configuration,
  # keeping only safe (non-credential) variables and injecting proxy-specific env vars.
  #
  class CredentialFilter < ApplicationService
    PROXY_VARS = %w[http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY].to_set.freeze

    EXPLICIT_SAFE_VARS = %w[
      RAILS_ENV
      BASE_IMAGE
      SSL_CERT_FILE
      DEPENDABOT_NATIVE_HELPERS_PATH
      DEPENDABOT_JOB_PATH
    ].to_set.freeze

    # :reek:UncommunicativeParameterName { accept: ca_cert_base64 }

    # @param environment [Hash] env var name to value from the compose template
    # @param proxy_url [String] URL of the dependabot proxy
    # @param ca_cert_base64 [String] Base64-encoded CA certificate PEM
    def initialize(environment:, proxy_url:, ca_cert_base64:)
      @environment = environment
      @proxy_url = proxy_url
      @ca_cert_base64 = ca_cert_base64
    end

    # @return [Hash] filtered environment with proxy vars injected
    def call
      filtered = environment.each_with_object({}) do |(key, value), hash|
        hash[key] = value if allowed?(key)
      end

      inject_proxy_vars(filtered)
    end

    private

    attr_reader :environment, :proxy_url, :ca_cert_base64

    # @param key [String] environment variable name
    # @return [Boolean]
    def allowed?(key)
      return false if credential_env_vars.include?(key)
      return false if PROXY_VARS.include?(key)

      allowlisted_pattern?(key) || EXPLICIT_SAFE_VARS.include?(key)
    end

    # Derive credential env var names from CredentialsConfig
    #
    # @return [Set<String>]
    def credential_env_vars
      @credential_env_vars ||= CredentialsConfig.config_attributes
                                                .to_set { |attr| "#{CredentialsConfig.env_prefix}_#{attr}".upcase }
    end

    # @param key [String] environment variable name
    # @return [Boolean]
    def allowlisted_pattern?(key)
      key.start_with?("SETTINGS__", "DEPENDABOT_", "INPUT_")
    end

    # @param filtered [Hash] the filtered environment hash
    # @return [Hash]
    def inject_proxy_vars(filtered)
      filtered.merge(
        "http_proxy" => proxy_url,
        "https_proxy" => proxy_url,
        "PROXY_CA_CERT" => ca_cert_base64
      )
    end
  end
end
