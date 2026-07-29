# frozen_string_literal: true

require "dependabot/schema/updater"

RSpec.describe Dependabot::Schema::Updater do
  let(:schema_root) { Rails.root.join("tmp/schema-updater-spec") }
  let(:sources) { instance_double(Dependabot::Schema::UpstreamSources) }
  let(:job_source) do
    <<~RUBY
      PERMITTED_KEYS = T.let(
        %i(package_manager source new_option optional_option security_updates_only).freeze,
        T::Array[Symbol]
      )
      def initialize(attributes)
        @definition = Definition.from_hash(attributes)
      end
    RUBY
  end
  let(:job_definition_source) do
    <<~RUBY
      def self.from_hash(hash)
        new(
          id: required_string(hash, :id),
          package_manager: required_string(hash, :package_manager),
          source: parsed_source(hash),
          new_option: hash.fetch(:new_option),
          optional_option: hash.fetch(:optional_option, nil),
          security_updates_only: required_boolean(hash, :security_updates_only)
        )
      end

      def self.parsed_source(hash)
        hash.fetch(:source)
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
  let(:cli_job_model_source) do
    <<~GO
      package model

      type Job struct {
        PackageManager string `json:"package-manager" yaml:"package-manager"`
        Source Source `json:"source" yaml:"source"`
        CliOption []string `json:"cli-option,omitempty" yaml:"cli-option,omitempty"`
        Dependencies []string `json:"dependencies,omitempty" yaml:"dependencies,omitempty"`
        CommitMessageOptions *CommitOptions `json:"commit-message-options" yaml:"commit-message-options"`
        NullableOption *string `json:"nullable-option,omitempty" yaml:"nullable-option,omitempty"`
      }

      type Source struct {
        Directory string `json:"directory,omitempty" yaml:"directory,omitempty"`
        Branch string `json:"branch,omitempty" yaml:"branch,omitempty"`
      }

      type CommitOptions struct {
        Prefix string `json:"prefix,omitempty" yaml:"prefix,omitempty"`
        IncludeScope bool `json:"include-scope,omitempty" yaml:"include-scope,omitempty"`
      }
    GO
  end
  let(:cli_update_model_source) do
    <<~GO
      package model

      type MarkAsProcessed struct {
        BaseCommitSha string `json:"base-commit-sha" yaml:"base-commit-sha"`
      }

      type UpdatePullRequest struct {
        DependencyNames []string `json:"dependency-names" yaml:"dependency-names"`
        DependencyGroup map[string]any `json:"dependency-group" yaml:"dependency-group,omitempty"`
      }
    GO
  end

  before do
    FileUtils.rm_rf(schema_root)
    allow(sources).to receive(:fetch).with(:core_job_model).and_return(job_source)
    allow(sources).to receive(:fetch).with(:core_job_definition).and_return(job_definition_source)
    allow(sources).to receive(:fetch).with(:core_api_client).and_return(api_client_source)
    allow(sources).to receive(:fetch).with(:core_job_fixture).and_return(job_fixture_source)
    allow(sources).to receive(:fetch).with(:cli_job_model).and_return(cli_job_model_source)
    allow(sources).to receive(:fetch).with(:cli_update_model).and_return(cli_update_model_source)
    described_class.call(sources: sources, schema_root: schema_root)
  end

  after do
    FileUtils.rm_rf(schema_root)
  end

  def generated_job
    JSON.parse(schema_root.join("job.schema.json").read).fetch("$defs").fetch("job")
  end

  it "generates job keys from upstream core and fixture sources" do
    expect(generated_job.fetch("properties")).to include("new-option" => {}, "fixture-only" => {})
    expect(generated_job.fetch("required")).to contain_exactly(
      "new-option", "package-manager", "security-updates-only", "source"
    )
  end

  it "generates job property types from CLI models" do
    expect(generated_job.fetch("properties")).to include("cli-option" => { "type" => "array",
                                                                           "items" => { "type" => "string" } })
    expect(generated_job.fetch("properties")).to include("nullable-option" => { "type" => %w[string null] })
  end

  it "generates job property service and nullability overrides" do
    expect(generated_job.fetch("properties")).to include("dependencies" => { "type" => %w[array null],
                                                                             "items" => { "type" => "string" } })
    expect(generated_job.dig("properties", "source", "properties", "directory")).to eq("type" => %w[string null])
    expect(generated_job.dig("properties", "commit-message-options", "properties", "include-scope")).to eq(
      "type" => %w[boolean null]
    )
    expect(generated_job.fetch("properties")).to include("enable-beta-ecosystems" => { "type" => "boolean" })
  end

  it "generates callback schema from upstream API client source" do
    callback = JSON.parse(schema_root.join("internal_api/mark_as_processed.schema.json").read)

    expect(callback.dig("properties", "data", "properties")).to include("new-field" => {})
    expect(callback.dig("properties", "data", "properties")).to include("base-commit-sha" => { "type" => "string" })
  end

  it "adds grouped update callback keys from CLI models" do
    callback = JSON.parse(schema_root.join("internal_api/update_pull_request.schema.json").read)

    expect(callback.dig("properties", "data", "properties")).to include(
      "dependency-group" => { "type" => %w[object null], "additionalProperties" => true }
    )
    expect(callback.dig("properties", "data", "required")).not_to include("dependency-group")
  end
end
