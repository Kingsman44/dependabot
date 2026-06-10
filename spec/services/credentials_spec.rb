# frozen_string_literal: true

describe Credentials, type: :config do
  subject(:credentials) { described_class.call(project_gitlab_token, metadata: false) }

  let(:gitlab_token) { global_gitlab_token }
  let(:github_token) { nil }
  let(:global_gitlab_token) { "test_token" }
  let(:project_gitlab_token) { nil }

  let(:env) do
    {
      "SETTINGS__GITLAB_ACCESS_TOKEN" => global_gitlab_token,
      "SETTINGS__GITHUB_ACCESS_TOKEN" => github_token
    }
  end

  let(:gitlab_creds) do
    {
      "type" => "git_source",
      "host" => URI(AppConfig.gitlab_url).host,
      "username" => "x-access-token",
      "password" => gitlab_token
    }
  end

  let(:github_creds) do
    {
      "type" => "git_source",
      "host" => "github.com",
      "username" => "x-access-token",
      "password" => github_token
    }
  end

  let(:gitlab_metadata) do
    { "type" => "git_source", "host" => URI(AppConfig.gitlab_url).host }
  end

  let(:github_metadata) do
    { "type" => "git_source", "host" => "github.com" }
  end

  around do |example|
    with_env(env) { example.run }
  end

  context "with gitlab credentials" do
    it "contains gitlab credentials" do
      expect(credentials.map(&:to_h)).to eq([gitlab_creds])
    end
  end

  context "with github credentials" do
    let(:github_token) { "token" }

    it "contains github credentials" do
      expect(credentials.map(&:to_h)).to eq([github_creds, gitlab_creds])
    end
  end

  context "with project gitlab access token" do
    let(:project_gitlab_token) { "project-token" }
    let(:gitlab_token) { project_gitlab_token }

    it "overrides global gitlab access token" do
      expect(credentials.map(&:to_h)).to eq([gitlab_creds])
    end
  end

  context "with metadata" do
    let(:github_token) { "token" }

    context "when metadata is true" do
      subject(:credentials) { described_class.call(project_gitlab_token, metadata: true) }

      it "removes username and password from credentials" do
        expect(credentials.map(&:to_h)).to eq([github_metadata, gitlab_metadata])
      end
    end

    context "when metadata is false" do
      subject(:credentials) { described_class.call(project_gitlab_token, metadata: false) }

      it "returns full credentials" do
        expect(credentials.map(&:to_h)).to eq([github_creds, gitlab_creds])
      end
    end

    context "when metadata is not passed" do
      subject(:credentials) { described_class.call(project_gitlab_token) }

      it "strips secrets and usernames by default" do
        expect(credentials.map(&:to_h)).to eq([github_metadata, gitlab_metadata])
      end
    end
  end
end
