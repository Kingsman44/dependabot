# frozen_string_literal: true

require "open3"

# Self signed certs setup to be added before dependency update actions
#
module CertWrapper
  LOCAL_CA_CERT = "/usr/local/share/ca-certificates/custom-ca-bundle.crt"
  PROXY_CA_CERT_PATH = "/usr/local/share/ca-certificates/proxy-ca.crt"

  def call
    if proxy_ca_cert_encoded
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
    pem = Base64.strict_decode64(proxy_ca_cert_encoded)

    log(:info, "  writing proxy CA cert to '#{PROXY_CA_CERT_PATH}'")
    File.write(PROXY_CA_CERT_PATH, pem)
    ENV["NODE_EXTRA_CA_CERTS"] ||= PROXY_CA_CERT_PATH
    log(:info, "  running update-ca-certificates")
    out, status = Open3.capture2e("update-ca-certificates")

    if status.success?
      log(:info, "  successfully installed proxy CA certificate")
    else
      log(:warn, "  failed to install proxy CA certificate:\n#{out}")
    end
  end

  # Create a local cert bundle file with the system CA certs and the custom cert
  #
  # @return [void]
  def setup_self_signed_certs
    return unless cert_file
    return if empty_cert_volume_on_compose_deploy?

    log(:info, "SSL_CERT_FILE variable set, setting up additional certs")
    return unless set_up_certs?

    out, status = setup_certs

    if status.success?
      log(:info, "  successfully set up additional certs")
    else
      log(:warn, "  failed to set up additional certs:\n#{out}")
    end
  end

  # Setup the custom cert file
  #
  # @return [Array]
  def setup_certs
    log(:info, "  creating local CA bundle '#{LOCAL_CA_CERT}'")
    FileUtils.cp(cert_file, LOCAL_CA_CERT)
    log(:info, "  adding cert path to NODE_EXTRA_CA_CERTS environment variable")
    ENV["NODE_EXTRA_CA_CERTS"] ||= cert_file
    log(:info, "  running update-ca-certificates")
    Open3.capture2e("update-ca-certificates")
  end

  # Set up certs if the cert file exists
  #
  # @return [Boolean]
  def set_up_certs?
    if !File.file?(cert_file)
      log(:warn, "  SSL_CERT_FILE is set to an invalid path: '#{cert_file}'")
      return false
    elsif File.empty?(cert_file)
      log(:warn, "  SSL_CERT_FILE is empty: '#{cert_file}'")
      return false
    elsif File.file?(LOCAL_CA_CERT)
      log(:warn, "  local CA certs bundle '#{LOCAL_CA_CERT}' already exists, skipping!")
      return false
    end

    true
  end

  # Check if cert file is the default empty folder in compose deployment
  # Compose setup will create an empty volume mount for the cert file when variable for custom ssl cert is not set
  #
  # @return [Boolean]
  def empty_cert_volume_on_compose_deploy?
    !AppConfig.standalone? && UpdaterConfig.compose_deployment? && File.directory?(cert_file)
  end

  # Base64-encoded proxy CA certificate from env
  #
  # @return [String, nil]
  def proxy_ca_cert_encoded
    @proxy_ca_cert_encoded ||= ENV["PROXY_CA_CERT"].presence
  end

  # Custom ssl cert file
  #
  # @return [String]
  def cert_file
    @cert_file ||= ENV["SSL_CERT_FILE"]
  end
end
