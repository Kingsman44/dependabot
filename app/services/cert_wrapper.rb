# frozen_string_literal: true

require "open3"

# Self signed certs setup to be added before dependency update actions
#
class CertWrapper < ApplicationService
  class CertSetupError < StandardError; end

  CA_CERT_BUNDLE = "/usr/local/share/ca-certificates/custom-ca-bundle.crt"
  SYSTEM_CA_BUNDLE = "/etc/ssl/certs/ca-certificates.crt"

  def call
    return setup_proxy_ca_cert if UpdaterConfig.credential_proxy_enabled?

    setup_self_signed_certs
  rescue StandardError => e
    log_error(e, message_prefix: "Certificate setup failed")
    raise e
  end

  private

  # Install proxy CA certificate from Base64-encoded env var
  #
  # @return [void]
  def setup_proxy_ca_cert
    log(:info, "Setting up temporary CA bundle with proxy CA certificate")
    setup_cert(proxy_ca_cert)
  end

  # Create a local cert bundle file with the system CA certs and the custom cert
  #
  # @return [void]
  def setup_self_signed_certs
    return unless custom_ca_cert

    log(:info, "Custom certificates set, installing custom CA certificate")
    setup_cert(Base64.strict_decode64(custom_ca_cert))
  end

  # Setup the custom cert file
  #
  # @param pem [String] PEM-encoded certificate
  # @return [void]
  def setup_cert(pem)
    log(:info, "  creating local CA bundle '#{CA_CERT_BUNDLE}'")
    File.write(CA_CERT_BUNDLE, pem)

    log(:info, "  running update-ca-certificates")
    out, status = Open3.capture2e("update-ca-certificates")
    raise(CertSetupError, "Failed to install CA certificate: #{out}") unless status.success?

    set_tool_cert_vars!
    log(:info, "  successfully installed CA certificate")
  end

  # Base64-encoded proxy CA certificate from env
  #
  # @return [String, nil]
  def proxy_ca_cert
    @proxy_ca_cert ||= ENV["PROXY_CA_CERT"].then do |cert|
      raise(CertSetupError, "Proxy CA certificates missing!") if cert.blank?

      EncryptHelper.decrypt_deterministic(cert)
    end
  end

  # Custom ssl cert file
  #
  # @return [String]
  def custom_ca_cert
    @custom_ca_cert ||= ENV["CUSTOM_CA_CERT"]
  end

  # Set tool specific ssl related variables
  #
  # @return [void]
  def set_tool_cert_vars!
    # Point node to custom CA bundle
    ENV["NODE_EXTRA_CA_CERTS"] = CA_CERT_BUNDLE
    # Set system CA bundle for tools that may rely on it and don't read system certs by default (like uv)
    # Only set if not already set to avoid overwriting any custom path set by the user
    ENV["SSL_CERT_FILE"] ||= SYSTEM_CA_BUNDLE
  end
end
