# frozen_string_literal: true

require "base64"
require "dependabot/schema/upstream_sources"

RSpec.describe Dependabot::Schema::UpstreamSources do
  let(:client) { instance_double(Octokit::Client) }

  before do
    allow(Octokit::Client).to receive(:new).and_return(client)
  end

  it "fetches upstream source from GitHub contents API" do
    allow(client).to receive(:contents).and_return(github_content("job source"))
    source = described_class.new(omnibus_version: "0.380.0")

    result = source.fetch(:core_job_model)

    expect(result).to eq("job source")
    expect(client).to have_received(:contents).with(
      "dependabot/dependabot-core",
      path: "updater/lib/dependabot/job.rb",
      ref: "v0.380.0"
    )
  end

  it "fetches the upstream job definition source" do
    allow(client).to receive(:contents).and_return(github_content("job definition source"))

    described_class.new(omnibus_version: "0.389.0").fetch(:core_job_definition)

    expect(client).to have_received(:contents).with(
      "dependabot/dependabot-core",
      path: "updater/lib/dependabot/job/definition.rb",
      ref: "v0.389.0"
    )
  end

  it "allows overriding CLI ref for deterministic tests" do
    allow(client).to receive(:contents).and_return(github_content("update source"))
    source = described_class.new(omnibus_version: "0.380.0", cli_ref: "v1.88.0")

    source.fetch(:cli_update_model)

    expect(client).to have_received(:contents).with(
      "dependabot/cli",
      path: "internal/model/update.go",
      ref: "v1.88.0"
    )
  end

  it "authenticates with GitHub token from environment" do
    allow(client).to receive(:contents).and_return(github_content("job source"))

    with_env("GITHUB_TOKEN" => "github-token") do
      described_class.new(omnibus_version: "0.380.0").fetch(:core_job_model)
    end

    expect(Octokit::Client).to have_received(:new).with(access_token: "github-token")
  end

  it "falls back to gh token from environment" do
    allow(client).to receive(:contents).and_return(github_content("job source"))

    with_env("GITHUB_TOKEN" => nil, "GH_TOKEN" => "gh-token") do
      described_class.new(omnibus_version: "0.380.0").fetch(:core_job_model)
    end

    expect(Octokit::Client).to have_received(:new).with(access_token: "gh-token")
  end

  it "reads omnibus version from Gemfile.lock" do
    lockfile = "    dependabot-omnibus (0.380.0)\n"

    expect(described_class.omnibus_version(lockfile)).to eq("0.380.0")
  end

  def github_content(source)
    double(content: Base64.strict_encode64(source))
  end
end
