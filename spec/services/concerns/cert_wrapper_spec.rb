# frozen_string_literal: true

describe CertWrapper do
  subject(:run_service) { test_service_class.call }

  let(:ca_pem) { "-----BEGIN CERTIFICATE-----\nproxy-ca-cert\n-----END CERTIFICATE-----\n" }
  let(:ca_base64) { nil }
  let(:ca_proxy_encrypted) { nil }
  let(:ssl_cert_file) { nil }

  let(:env_dup) do
    ENV.to_h.merge({
      "PROXY_CA_CERT" => ca_proxy_encrypted,
      "CUSTOM_CA_CERT" => ca_base64,
      "SSL_CERT_FILE" => ssl_cert_file,
      "NODE_EXTRA_CA_CERTS" => nil
    })
  end

  let(:test_service_class) do
    Class.new(ApplicationService) do
      prepend CertWrapper

      def call
        # no-op base for testing the concern
      end

      # Expose log method for the concern
      def log(level, message)
        Rails.logger.send(level, message)
      end
    end
  end

  before do
    stub_const("ENV", env_dup)

    allow(File).to receive(:write).with(CertWrapper::CA_CERT_BUNDLE, ca_pem)
    allow(Open3).to receive(:capture2e)
      .with("update-ca-certificates")
      .and_return(["", instance_double(Process::Status, success?: true)])
  end

  shared_examples "cert setup" do |proxy_enabled|
    before do
      allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(proxy_enabled)
    end

    it "writes decoded cert to proxy CA path" do
      run_service

      expect(File).to have_received(:write).with(CertWrapper::CA_CERT_BUNDLE, ca_pem)
    end

    it "runs update-ca-certificates" do
      run_service

      expect(Open3).to have_received(:capture2e).with("update-ca-certificates")
    end

    it "sets NODE_EXTRA_CA_CERTS" do
      run_service

      expect(env_dup["NODE_EXTRA_CA_CERTS"]).to eq(CertWrapper::CA_CERT_BUNDLE)
    end

    it "sets SSL_CERT_FILE to the merged system bundle so uv's rustls backend trusts the proxy CA" do
      run_service

      expect(env_dup["SSL_CERT_FILE"]).to eq(CertWrapper::SYSTEM_CA_BUNDLE)
    end

    context "when SSL_CERT_FILE is already set" do
      let(:ssl_cert_file) { "/path/to/custom/cert.pem" }

      it "does not override SSL_CERT_FILE" do
        run_service

        expect(env_dup["SSL_CERT_FILE"]).to eq(ssl_cert_file)
      end
    end
  end

  context "with proxy enabled" do
    let(:ca_proxy_encrypted) { EncryptHelper.encrypt_for_proxy(ca_pem) }

    it_behaves_like "cert setup", true
  end

  context "with proxy disabled and custom cert present" do
    let(:ca_base64) { Base64.strict_encode64(ca_pem) }

    it_behaves_like "cert setup", false
  end

  context "with proxy disabled and no custom cert" do
    before do
      allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(false)
    end

    it "does not setup certs" do
      run_service

      expect(File).not_to have_received(:write)
      expect(Open3).not_to have_received(:capture2e).with("update-ca-certificates")
    end
  end
end
