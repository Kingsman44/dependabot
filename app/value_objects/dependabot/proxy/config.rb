# frozen_string_literal: true

module Dependabot
  module Proxy
    # Value object holding all data needed for proxy container deployment.
    #
    class Config
      attr_reader :proxy_image, :ca_cert, :ca_key, :config_json, :custom_cert

      # @param proxy_image [String] Docker image for the proxy container
      # @param ca_cert [String] PEM-encoded CA certificate
      # @param ca_key [String] PEM-encoded CA private key
      # @param config_json [String] JSON config for the proxy (credentials + CA)
      # @param custom_cert [String, nil] PEM-encoded custom SSL certificate content
      def initialize(proxy_image:, ca_cert:, ca_key:, config_json:, custom_cert: nil)
        @proxy_image = proxy_image
        @ca_cert = ca_cert
        @ca_key = ca_key
        @config_json = config_json
        @custom_cert = custom_cert
      end
    end
  end
end
