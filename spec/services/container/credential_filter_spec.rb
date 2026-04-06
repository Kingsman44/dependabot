# frozen_string_literal: true

describe Container::CredentialFilter do
  subject(:result) { described_class.call(environment: environment, proxy_url: proxy_url, ca_cert_base64: ca_cert) }

  let(:proxy_url) { "http://proxy-container:1080" }
  let(:ca_cert) { "dGVzdC1jZXJ0LWRhdGE=" }

  let(:environment) do
    {
      "SETTINGS__DEPLOY_MODE" => "standalone",
      "SETTINGS__LOG_LEVEL" => "info",
      "SETTINGS__GITLAB_ACCESS_TOKEN" => "glpat-secret",
      "SETTINGS__GITHUB_ACCESS_TOKEN" => "ghp_secret",
      "SETTINGS__GITLAB_AUTH_TOKEN" => "webhook-secret",
      "DEPENDABOT_NATIVE_HELPERS_PATH" => "/helpers",
      "DEPENDABOT_JOB_PATH" => "/job",
      "INPUT_SECURITY_ADVISORIES" => "[{\"id\":1}]",
      "RAILS_ENV" => "production",
      "BASE_IMAGE" => "ghcr.io/dependabot-gitlab/dependabot",
      "SSL_CERT_FILE" => "/etc/ssl/certs/ca-certificates.crt",
      "DOCKERHUB_PASSWORD" => "secret123",
      "SOME_RANDOM_VAR" => "value",
      "http_proxy" => "http://old-proxy:8080",
      "HTTP_PROXY" => "http://old-proxy:8080",
      "https_proxy" => "http://old-proxy:8080",
      "HTTPS_PROXY" => "http://old-proxy:8080",
      "no_proxy" => "localhost",
      "NO_PROXY" => "localhost"
    }
  end

  it "keeps allowed SETTINGS__ vars" do
    expect(result).to include("SETTINGS__DEPLOY_MODE" => "standalone", "SETTINGS__LOG_LEVEL" => "info")
  end

  it "removes credential settings derived from CredentialsConfig" do
    expect(result).not_to have_key("SETTINGS__GITLAB_ACCESS_TOKEN")
    expect(result).not_to have_key("SETTINGS__GITHUB_ACCESS_TOKEN")
    expect(result).not_to have_key("SETTINGS__GITLAB_AUTH_TOKEN")
  end

  it "keeps DEPENDABOT_* vars" do
    expect(result).to include("DEPENDABOT_NATIVE_HELPERS_PATH" => "/helpers", "DEPENDABOT_JOB_PATH" => "/job")
  end

  it "keeps INPUT_* vars" do
    expect(result).to include("INPUT_SECURITY_ADVISORIES" => "[{\"id\":1}]")
  end

  it "keeps explicit safe vars" do
    expect(result).to include("RAILS_ENV" => "production", "BASE_IMAGE" => "ghcr.io/dependabot-gitlab/dependabot")
    expect(result).to include("SSL_CERT_FILE" => "/etc/ssl/certs/ca-certificates.crt")
  end

  it "removes unknown vars" do
    expect(result).not_to have_key("DOCKERHUB_PASSWORD")
    expect(result).not_to have_key("SOME_RANDOM_VAR")
  end

  it "removes existing proxy vars from input" do
    expect(result).not_to have_key("HTTP_PROXY")
    expect(result).not_to have_key("HTTPS_PROXY")
    expect(result).not_to have_key("NO_PROXY")
    expect(result).not_to have_key("no_proxy")
  end

  it "injects http_proxy and https_proxy pointing to proxy_url" do
    expect(result).to include("http_proxy" => proxy_url, "https_proxy" => proxy_url)
  end

  it "injects PROXY_CA_CERT with base64 cert value" do
    expect(result).to include("PROXY_CA_CERT" => ca_cert)
  end

  it "returns a new hash without mutating input" do
    original = environment.dup
    result

    expect(environment).to eq(original)
    expect(result).not_to equal(environment)
  end

  context "with empty environment" do
    let(:environment) { {} }

    it "returns proxy vars and ca cert only" do
      expect(result).to eq(
        "http_proxy" => proxy_url,
        "https_proxy" => proxy_url,
        "PROXY_CA_CERT" => ca_cert
      )
    end
  end
end
