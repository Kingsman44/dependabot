# frozen_string_literal: true

module Dependabot
  module Proxy
    # Assembles a Proxy::Config value object from project credentials and registries.
    #
    # Generates a self-signed CA certificate, builds the proxy config JSON, and
    # packages everything the proxy container needs into an immutable Config.
    #
    class Context < ApplicationService
      CA_SUBJECT = "/CN=Dependabot Proxy CA"
      CA_VALIDITY_PERIOD = 24 * 60 * 60 # 1 day — sufficient for a single update run
      CA_KEY_SIZE = 2048

      # @param credentials [Array<Dependabot::Credential>] full credentials with secrets
      # @param registries [Array<Dependabot::Credential>] full registry credentials with secrets
      # @param custom_cert [String, nil] PEM-encoded custom SSL certificate content
      def initialize(credentials:, registries:, custom_cert: nil)
        @credentials = credentials
        @registries = registries
        @custom_cert = custom_cert
      end

      # @return [Dependabot::Proxy::Config]
      def call
        key = OpenSSL::PKey::RSA.new(CA_KEY_SIZE)
        cert = build_ca_certificate(key)

        Config.new(
          ca_cert: cert.to_pem,
          ca_key: key.to_pem,
          config_json: build_config_json(cert, key)
        )
      end

      private

      attr_reader :credentials, :registries

      # @param key [OpenSSL::PKey::RSA]
      # @return [OpenSSL::X509::Certificate]
      def build_ca_certificate(key)
        cert = OpenSSL::X509::Certificate.new
        configure_ca_certificate(cert, key)
        add_ca_extensions(cert)
        cert.sign(key, OpenSSL::Digest.new("SHA256"))
        cert
      end

      # @param cert [OpenSSL::X509::Certificate]
      # @param key [OpenSSL::PKey::RSA]
      # @return [void]
      def configure_ca_certificate(cert, key)
        cert.version = 2
        cert.serial = OpenSSL::BN.rand(128)
        cert.subject = OpenSSL::X509::Name.parse(CA_SUBJECT)
        cert.issuer = cert.subject
        cert.public_key = key.public_key
        cert.not_before = Time.now.utc
        cert.not_after = cert.not_before + CA_VALIDITY_PERIOD
      end

      # @param cert [OpenSSL::X509::Certificate]
      # @return [void]
      def add_ca_extensions(cert)
        ef = OpenSSL::X509::ExtensionFactory.new
        ef.subject_certificate = cert
        ef.issuer_certificate = cert

        cert.add_extension(ef.create_extension("basicConstraints", "CA:TRUE", true))
        cert.add_extension(ef.create_extension("keyUsage", "keyCertSign, cRLSign", true))
        cert.add_extension(ef.create_extension("subjectKeyIdentifier", "hash"))
        cert.add_extension(ef.create_extension("authorityKeyIdentifier", "keyid:always"))
      end

      # @param cert [OpenSSL::X509::Certificate]
      # @param key [OpenSSL::PKey::RSA]
      # @return [String]
      def build_config_json(cert, key)
        JSON.pretty_generate(
          all_credentials: (credentials + registries).map(&:to_h),
          ca: { cert: cert.to_pem, key: key.to_pem }
        )
      end
    end
  end
end
