# frozen_string_literal: true

require "open3"

# Self signed certs setup to be added before dependency update actions
#
module CertWrapper
  CA_CERT_BUNDLE = "/usr/local/share/ca-certificates/custom-ca-bundle.crt"

  def call
    if UpdaterConfig.credential_proxy_enabled?
      setup_proxy_ca_cert
    else
      setup_self_signed_certs
    end

    super
  end

  private

  # Install proxy CA certificate from Base64-encoded env var
  #
  # @return [void]
  def setup_proxy_ca_cert
    log(:info, "PROXY_CA_CERT set, installing proxy CA certificate")
    setup_cert(proxy_ca_cert)
  end

  # Create a local cert bundle file with the system CA certs and the custom cert
  #
  # @return [void]
  def setup_self_signed_certs
    return unless custom_ca_cert

    log(:info, "Custom certificates set, installing custom CA certificate")
    setup_cert(custom_ca_cert)
  end

  # Setup the custom cert file
  #
  # @param encoded_cert [String] Base64-encoded certificate
  # @return [Array]
  def setup_cert(encoded_cert)
    pem = Base64.strict_decode64(encoded_cert)

    log(:info, "  creating local CA bundle '#{CA_CERT_BUNDLE}'")
    File.write(CA_CERT_BUNDLE, pem)
    ENV["NODE_EXTRA_CA_CERTS"] = CA_CERT_BUNDLE
    # Yarn Berry (v4+) uses its own HTTP client that may not honor NODE_EXTRA_CA_CERTS.
    # httpsCaFilePath (env: YARN_HTTPS_CA_FILE_PATH) ensures Yarn trusts MITM proxy certs.
    ENV["YARN_HTTPS_CA_FILE_PATH"] = CA_CERT_BUNDLE
    log(:info, "  running update-ca-certificates")
    out, status = Open3.capture2e("update-ca-certificates")

    if status.success?
      log(:info, "  successfully installed CA certificate")
    else
      log(:warn, "  failed to install CA certificate:\n#{out}")
    end
  end

  # Base64-encoded proxy CA certificate from env
  #
  # @return [String, nil]
  def proxy_ca_cert
    @proxy_ca_cert ||= ENV["PROXY_CA_CERT"].presence
  end

  # Custom ssl cert file
  #
  # @return [String]
  def custom_ca_cert
    @custom_ca_cert ||= ENV["CUSTOM_CA_CERT"]
  end
end
