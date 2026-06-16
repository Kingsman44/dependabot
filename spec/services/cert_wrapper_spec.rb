# frozen_string_literal: true

describe CertWrapper do
  subject(:run_cert_setup) { described_class.call }

  let(:ca_pem) { "-----BEGIN CERTIFICATE-----\nproxy-ca-cert\n-----END CERTIFICATE-----\n" }
  let(:ca_base64) { nil }
  let(:ca_proxy_encrypted) { nil }
  let(:ssl_cert_file) { nil }

  let(:env_dup) do
    ENV.to_h.merge({
      "PROXY_CA_CERT" => ca_proxy_encrypted,
      "CUSTOM_CA_CERT" => ca_base64
    })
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
      run_cert_setup

      expect(File).to have_received(:write).with(CertWrapper::CA_CERT_BUNDLE, ca_pem)
    end

    it "runs update-ca-certificates" do
      run_cert_setup

      expect(Open3).to have_received(:capture2e).with("update-ca-certificates")
    end
  end

  context "with proxy enabled" do
    let(:ca_proxy_encrypted) { EncryptHelper.encrypt_deterministic(ca_pem) }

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
      run_cert_setup

      expect(File).not_to have_received(:write)
      expect(Open3).not_to have_received(:capture2e).with("update-ca-certificates")
    end
  end
end
