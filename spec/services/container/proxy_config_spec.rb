# frozen_string_literal: true

describe Container::ProxyConfig do
  subject(:config_json) { described_class.call(credentials: credentials, registries: registries, **ca_args) }

  let(:ca_cert) { "-----BEGIN CERTIFICATE-----\ntest-cert\n-----END CERTIFICATE-----" }
  let(:ca_key) { "-----BEGIN RSA PRIVATE KEY-----\ntest-key\n-----END RSA PRIVATE KEY-----" }
  let(:ca_args) { { ca_cert: ca_cert, ca_key: ca_key } }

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

  it "generates valid JSON" do
    expect { JSON.parse(config_json) }.not_to raise_error
  end

  it "includes all credentials in all_credentials array" do
    parsed = JSON.parse(config_json)

    expect(parsed["all_credentials"]).to include(
      hash_including("type" => "git_source", "host" => "github.com"),
      hash_including("type" => "git_source", "host" => "gitlab.example.com")
    )
  end

  it "includes all registries in all_credentials array" do
    parsed = JSON.parse(config_json)

    expect(parsed["all_credentials"]).to include(
      hash_including("type" => "docker_registry", "registry" => "registry.hub.docker.com")
    )
  end

  it "combines credentials and registries into a single array" do
    parsed = JSON.parse(config_json)

    expect(parsed["all_credentials"].length).to eq(3)
  end

  it "includes CA cert and key in ca object" do
    parsed = JSON.parse(config_json)

    expect(parsed["ca"]["cert"]).to eq(ca_cert)
    expect(parsed["ca"]["key"]).to eq(ca_key)
  end

  it "handles empty credentials array" do
    config = described_class.call(credentials: [], registries: registries, **ca_args)
    parsed = JSON.parse(config)

    expect(parsed["all_credentials"].length).to eq(1)
    expect(parsed["all_credentials"].first["type"]).to eq("docker_registry")
  end

  it "handles empty registries array" do
    config = described_class.call(credentials: credentials, registries: [], **ca_args)
    parsed = JSON.parse(config)

    expect(parsed["all_credentials"].length).to eq(2)
    expect(parsed["all_credentials"]).to all(include("type" => "git_source"))
  end

  it "converts credentials to hashes via to_h" do
    parsed = JSON.parse(config_json)
    first = parsed["all_credentials"].first

    expect(first).to be_a(Hash)
    expect(first).to eq(git_credential.to_h)
  end
end
