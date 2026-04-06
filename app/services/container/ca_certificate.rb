# frozen_string_literal: true

module Container
  class CaCertificate < ApplicationService
    Result = Struct.new(:cert, :key)

    SUBJECT = "/CN=Dependabot Proxy CA"
    VALIDITY_PERIOD = 24 * 60 * 60 # 1 day — sufficient for a single update run
    KEY_SIZE = 2048

    # Generate a self-signed CA certificate and RSA private key
    #
    # @return [Container::CaCertificate::Result] with `.cert` (PEM string) and `.key` (PEM string)
    def call
      key = OpenSSL::PKey::RSA.new(KEY_SIZE)
      cert = build_certificate(key)

      Result.new(cert: cert.to_pem, key: key.to_pem)
    end

    private

    # @param [OpenSSL::PKey::RSA] key
    # @return [OpenSSL::X509::Certificate]
    def build_certificate(key)
      cert = OpenSSL::X509::Certificate.new
      configure_certificate(cert, key)
      add_extensions(cert)
      cert.sign(key, OpenSSL::Digest.new("SHA256"))
      cert
    end

    # @param [OpenSSL::X509::Certificate] cert
    # @param [OpenSSL::PKey::RSA] key
    # @return [void]
    def configure_certificate(cert, key)
      cert.version = 2
      cert.serial = OpenSSL::BN.rand(128)
      cert.subject = OpenSSL::X509::Name.parse(SUBJECT)
      cert.issuer = cert.subject
      cert.public_key = key.public_key
      cert.not_before = Time.now.utc
      cert.not_after = cert.not_before + VALIDITY_PERIOD
    end

    # @param [OpenSSL::X509::Certificate] cert
    # @return [void]
    def add_extensions(cert)
      ef = OpenSSL::X509::ExtensionFactory.new
      ef.subject_certificate = cert
      ef.issuer_certificate = cert

      cert.add_extension(ef.create_extension("basicConstraints", "CA:TRUE", true))
      cert.add_extension(ef.create_extension("keyUsage", "keyCertSign, cRLSign", true))
    end
  end
end
