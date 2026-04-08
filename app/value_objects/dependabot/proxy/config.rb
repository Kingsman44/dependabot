# frozen_string_literal: true

module Dependabot
  module Proxy
    # Immutable value object holding all data needed for proxy container deployment.
    #
    # Built by Proxy::Context, consumed by deploy-mode-specific proxy orchestrators
    # (Proxy::Compose::Orchestrator, Proxy::Kubernetes::Orchestrator).
    #
    class Config
      attr_reader :proxy_image, :ca_cert, :ca_key, :config_json, :cert_file, :ca_cert_base64

      # @param proxy_image [String] Docker image for the proxy container
      # @param ca_cert [String] PEM-encoded CA certificate
      # @param ca_key [String] PEM-encoded CA private key
      # @param config_json [String] JSON config for the proxy (credentials + CA)
      # @param cert_file [String, nil] host path to custom SSL cert file
      def initialize(proxy_image:, ca_cert:, ca_key:, config_json:, cert_file:)
        @proxy_image = proxy_image
        @ca_cert = ca_cert
        @ca_key = ca_key
        @config_json = config_json
        @cert_file = cert_file
        @ca_cert_base64 = Base64.strict_encode64(ca_cert)
        freeze
      end
    end
  end
end
