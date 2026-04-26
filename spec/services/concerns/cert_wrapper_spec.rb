# frozen_string_literal: true

describe CertWrapper do
  subject(:run_service) { test_service_class.call }

  let(:ca_pem) { "-----BEGIN CERTIFICATE-----\nproxy-ca-cert\n-----END CERTIFICATE-----\n" }
  let(:ca_base64) { Base64.strict_encode64(ca_pem) }
  let(:ca_proxy_encrypted) { EncryptHelper.encrypt_for_proxy(ca_pem) }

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
    allow(Open3).to receive(:capture2e)
      .with("update-ca-certificates")
      .and_return(["", instance_double(Process::Status, success?: true)])

    allow(File).to receive(:write).with(CertWrapper::CA_CERT_BUNDLE, ca_pem)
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
      with_env("NODE_EXTRA_CA_CERTS" => nil) do
        run_service

        expect(ENV["NODE_EXTRA_CA_CERTS"]).to eq(CertWrapper::CA_CERT_BUNDLE)
      end
    end

    it "sets SSL_CERT_FILE to the merged system bundle so uv's rustls backend trusts the proxy CA" do
      with_env("SSL_CERT_FILE" => nil) do
        run_service

        expect(ENV["SSL_CERT_FILE"]).to eq(CertWrapper::SYSTEM_CA_BUNDLE)
      end
    end
  end

  context "with proxy enabled" do
    around do |example|
      with_env("PROXY_CA_CERT" => ca_proxy_encrypted) { example.run }
    end

    it_behaves_like "cert setup", true
  end

  context "with proxy disabled and custom cert present" do
    around do |example|
      with_env("CUSTOM_CA_CERT" => ca_base64) { example.run }
    end

    it_behaves_like "cert setup", false
  end

  context "with proxy disabled and no custom cert" do
    before do
      allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(false)
    end

    around do |example|
      with_env("CUSTOM_CA_CERT" => nil) { example.run }
    end

    it "does not setup certs" do
      run_service

      expect(File).not_to have_received(:write)
      expect(Open3).not_to have_received(:capture2e).with("update-ca-certificates")
    end
  end
end
