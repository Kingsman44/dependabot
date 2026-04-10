# frozen_string_literal: true

describe Dependabot::Proxy::Context do
  subject(:result) { described_class.call(credentials: credentials, registries: registries, custom_cert: custom_cert) }

  let(:git_credential) do
    Dependabot::Credential.new("type" => "git_source", "host" => "github.com",
                               "username" => "x-access-token", "password" => "token123")
  end
  let(:gitlab_credential) do
    Dependabot::Credential.new("type" => "git_source", "host" => "gitlab.example.com",
                               "username" => "x-access-token", "password" => "token456")
  end
  let(:registry_credential) do
    Dependabot::Credential.new("type" => "docker_registry", "registry" => "registry.hub.docker.com",
                               "username" => "octocat", "password" => "secret")
  end

  let(:credentials) { [git_credential, gitlab_credential] }
  let(:registries) { [registry_credential] }
  let(:custom_cert) { "-----BEGIN CERTIFICATE-----\nMIIBfake...\n-----END CERTIFICATE-----\n" }
  let(:proxy_image) { "ghcr.io/dependabot/dependabot-updater-proxy:latest" }

  before do
    allow(UpdaterConfig).to receive(:proxy_image).and_return(proxy_image)
  end

  it "returns a Proxy::Config value object" do
    expect(result).to be_a(Dependabot::Proxy::Config)
  end

  it "populates proxy_image from UpdaterConfig" do
    expect(result.proxy_image).to eq(proxy_image)
  end

  it "passes custom_cert through to config" do
    expect(result.custom_cert).to eq(custom_cert)
  end

  it "provides PEM-encoded CA cert" do
    expect(result.ca_cert).to start_with("-----BEGIN CERTIFICATE-----")
  end

  describe "CA certificate generation" do
    let(:cert) { OpenSSL::X509::Certificate.new(result.ca_cert) }
    let(:key) { OpenSSL::PKey::RSA.new(result.ca_key) }

    it "generates valid PEM-encoded certificate and key" do
      expect(cert).to be_a(OpenSSL::X509::Certificate)
      expect(key).to be_a(OpenSSL::PKey::RSA)
      expect(key.private?).to be(true)
    end

    it "sets subject CN to Dependabot Proxy CA" do
      expect(cert.subject.to_s).to eq("/CN=Dependabot Proxy CA")
      expect(cert.issuer.to_s).to eq(cert.subject.to_s)
    end

    it "marks certificate as CA with correct key usage" do
      basic_constraints = cert.extensions.find { |e| e.oid == "basicConstraints" }
      key_usage = cert.extensions.find { |e| e.oid == "keyUsage" }

      expect(basic_constraints.value).to include("CA:TRUE")
      expect(key_usage.value).to include("Certificate Sign")
    end

    it "sets certificate validity to 1 day and signs with generated key" do
      expect(cert.not_after - cert.not_before).to be_within(10).of(24 * 60 * 60)
      expect(cert.verify(key)).to be(true)
    end

    it "generates a fresh keypair per invocation" do
      other = described_class.call(credentials: credentials, registries: registries, custom_cert: custom_cert)

      expect(result.ca_cert).not_to eq(other.ca_cert)
      expect(result.ca_key).not_to eq(other.ca_key)
    end
  end

  describe "config_json" do
    let(:parsed) { JSON.parse(result.config_json) }

    it "includes all credentials and registries in all_credentials" do
      expect(parsed["all_credentials"].length).to eq(3)
    end

    it "includes CA cert and key in ca object" do
      expect(parsed["ca"]["cert"]).to eq(result.ca_cert)
      expect(parsed["ca"]["key"]).to eq(result.ca_key)
    end

    it "handles empty credentials" do
      ctx = described_class.call(credentials: [], registries: registries, custom_cert: custom_cert)

      expect(JSON.parse(ctx.config_json)["all_credentials"].length).to eq(1)
    end

    it "handles empty registries" do
      ctx = described_class.call(credentials: credentials, registries: [], custom_cert: custom_cert)

      expect(JSON.parse(ctx.config_json)["all_credentials"].length).to eq(2)
    end
  end
end
