# frozen_string_literal: true

require "dependabot/updater/upstream_schema_sources"

RSpec.describe Dependabot::Updater::UpstreamSchemaSources do
  it "builds raw GitHub URLs from dependabot-omnibus version" do
    source = described_class.new(omnibus_version: "0.380.0")

    expect(source.url(:core_job_model)).to eq(
      "https://raw.githubusercontent.com/dependabot/dependabot-core/v0.380.0/updater/lib/dependabot/job.rb"
    )
    expect(source.url(:core_api_client)).to eq(
      "https://raw.githubusercontent.com/dependabot/dependabot-core/v0.380.0/updater/lib/dependabot/api_client.rb"
    )
  end

  it "reads omnibus version from Gemfile.lock" do
    lockfile = "    dependabot-omnibus (0.380.0)\n"

    expect(described_class.omnibus_version(lockfile)).to eq("0.380.0")
  end
end
