# frozen_string_literal: true

require "dependabot/updater/schema_updater"
require "dependabot/updater/upstream_schema_sources"

RSpec.describe Dependabot::Updater::SchemaUpdater do
  let(:schema_root) { Rails.root.join("tmp/schema-updater-spec") }
  let(:sources) { instance_double(Dependabot::Updater::UpstreamSchemaSources) }
  let(:job_source) do
    <<~RUBY
      PERMITTED_KEYS = T.let(%i(package_manager source new_option).freeze, T::Array[Symbol])
      def initialize(attributes)
        @id = attributes.fetch(:id)
        @package_manager = attributes.fetch(:package_manager)
        @source = attributes.fetch(:source)
        @new_option = attributes.fetch(:new_option)
      end
    RUBY
  end
  let(:job_fixture_source) do
    <<~YAML
      job:
        package-manager: bundler
        source:
          directory: "/"
        fixture-only: true
    YAML
  end
  let(:api_client_source) do
    <<~RUBY
      def mark_job_as_processed(base_commit_sha)
        body = { data: { "base-commit-sha": base_commit_sha, "new-field": true } }
        http_client.patch(path: api_url, body: body.to_json)
      end
    RUBY
  end

  before do
    FileUtils.rm_rf(schema_root)
    allow(sources).to receive(:fetch).with(:core_job_model).and_return(job_source)
    allow(sources).to receive(:fetch).with(:core_api_client).and_return(api_client_source)
    allow(sources).to receive(:fetch).with(:core_job_fixture).and_return(job_fixture_source)
    described_class.call(sources: sources, schema_root: schema_root)
  end

  after do
    FileUtils.rm_rf(schema_root)
  end

  it "generates job schema from upstream job source" do
    job = JSON.parse(schema_root.join("job.schema.json").read).fetch("$defs").fetch("job")

    expect(job.fetch("properties")).to include("new-option" => {}, "fixture-only" => {})
    expect(job.fetch("required")).to include("new-option")
    expect(job.fetch("required")).not_to include("id")
  end

  it "generates callback schema from upstream API client source" do
    callback = JSON.parse(schema_root.join("internal_api/mark_as_processed.schema.json").read)

    expect(callback.dig("properties", "data", "properties")).to include("new-field" => {})
  end

  it "adds NuGet grouped update callback keys without parsing C# sources" do
    callback = JSON.parse(schema_root.join("internal_api/update_pull_request.schema.json").read)

    expect(callback.dig("properties", "data", "properties")).to include("dependency-group" => {})
    expect(callback.dig("properties", "data", "required")).not_to include("dependency-group")
  end
end
