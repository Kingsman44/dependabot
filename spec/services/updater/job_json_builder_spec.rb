# frozen_string_literal: true

require "dependabot/updater/builder_context/service_context"
require "dependabot/updater/schema_validator"

describe Updater::JobJsonBuilder, :integration do
  subject(:payload) { described_class.call(context: context) }

  let!(:project) { create(:project, jobs_enabled: false) }
  let!(:update_job) do
    create(:update_job, project: project, name: "main", package_ecosystem: "bundler", directory: "/")
  end

  let(:job) { payload.fetch("job") }
  let(:context) { Dependabot::Updater::BuilderContext::ServiceContext.new(run_id: run.id) }
  let(:dependency_names) { [] }
  let(:dependency_group_to_refresh) { nil }
  let(:security_updates_only) { false }
  let(:ignore_rules) { false }
  let(:run) do
    create(
      :update_run,
      :running,
      job: update_job,
      dependency_names: dependency_names,
      dependency_group_to_refresh: dependency_group_to_refresh,
      ignore_rules: ignore_rules,
      security_updates_only: security_updates_only
    )
  end

  let(:config_entry) do
    {
      package_manager: "bundler", package_ecosystem: "bundler", name: "main", directory: "/", branch: "main",
      allow: [{ dependency_type: "direct" }],
      ignore: [ignore_rule, rack_ignore_rule],
      groups: groups,
      cooldown: cooldown,
      registries: ["npm"], reject_external_code: false, versioning_strategy: "widen", vendor: false
    }
  end

  let(:ignore_rule) do
    { dependency_name: "rails", versions: ["7.x"], update_types: ["version-update:semver-major"] }
  end

  let(:rack_ignore_rule) do
    { dependency_name: "rack", versions: ["3.x"], update_types: ["version-update:semver-minor"] }
  end

  let(:ignore_condition) do
    {
      "dependency-name" => "rails", "version-requirement" => "7.x",
      "update-types" => ["version-update:semver-major"]
    }
  end
  let(:rack_ignore_condition) do
    {
      "dependency-name" => "rack", "version-requirement" => "3.x",
      "update-types" => ["version-update:semver-minor"]
    }
  end

  let(:groups) do
    {
      "production-minor-patch" => {
        "patterns" => ["*"], "exclude-patterns" => ["ignored-*"], "dependency-type" => "production",
        "update-types" => %w[minor patch], "group-by" => "dependency-name"
      }
    }
  end

  let(:group_rules) do
    {
      "patterns" => ["*"], "exclude-patterns" => ["ignored-*"], "dependency-type" => "production",
      "update-types" => %w[minor patch], "group-by" => "dependency-name"
    }
  end

  let(:cooldown) { { default_days: 7, semver_major_days: 14, include: ["*"], exclude: ["test-dep"] } }
  let(:registries) do
    { "npm" => { "type" => "npm_registry", "url" => "https://npm.pkg.github.com", "token" => "${{NPM_TOKEN}}" } }
  end
  let(:existing_dependency) do
    { "dependency-name" => "rails", "dependency-version" => "test-0.2.0", "directory" => "/" }
  end

  before do
    create(:vulnerability, package: "rails")

    project.configuration.update!(updates: [config_entry], registries: registries)
  end

  around do |example|
    with_env("NPM_TOKEN" => "registry-token") { example.run }
  end

  it "builds the core upstream job shape" do
    expect(job).to include(
      "package-manager" => "bundler", "allowed-updates" => [{ "dependency-type" => "direct" }],
      "ignore-conditions" => [ignore_condition, rack_ignore_condition], "security-updates-only" => false,
      "updating-a-pull-request" => false, "experiments" => kind_of(Hash)
    )
  end

  it "builds the GitLab source" do
    expect(job.fetch("source")).to include(
      "provider" => "gitlab", "repo" => project.name, "directory" => update_job.directory,
      "api-endpoint" => "#{AppConfig.gitlab_url}/api/v4", "hostname" => URI(AppConfig.gitlab_url).host
    )
  end

  it "combines source credentials and selected registries at the top level" do
    expect(payload.fetch("credentials")).to include(
      include("type" => "git_source", "host" => URI(AppConfig.gitlab_url).host),
      include("type" => "npm_registry", "token" => "registry-token")
    )
    expect(job).not_to have_key("credentials")
  end

  it "builds actual job JSON from test data that satisfies the updater job schema" do
    result = Dependabot::Updater::SchemaValidator.call(schema: Schemas.updater_job_schema, payload: payload)

    expect(result).to be_success, result.error_message
  end

  it "validates the built job JSON against the updater job schema" do
    allow(Dependabot::Updater::SchemaValidator).to receive(:call).and_call_original

    described_class.call(context: context)

    expect(Dependabot::Updater::SchemaValidator).to have_received(:call).with(
      schema: Schemas.updater_job_schema,
      payload: kind_of(Hash)
    )
  end

  context "when built job JSON does not match the updater job schema" do
    before do
      allow(context).to receive(:config_entry).and_return(config_entry.merge(package_manager: nil))
    end

    it "raises a schema validation error" do
      expect { payload }.to raise_error(Schemas::ValidationError, /Invalid updater job JSON/)
    end
  end

  it "builds dependency groups" do
    expect(job.fetch("dependency-groups")).to contain_exactly(
      "name" => "production-minor-patch", "rules" => group_rules, "applies-to" => "version-updates"
    )
  end

  it "builds cooldown options" do
    expect(job.fetch("cooldown")).to eq(
      "default-days" => 7, "semver-major-days" => 14, "include" => ["*"], "exclude" => ["test-dep"]
    )
  end

  it "builds security advisories" do
    expect(job.fetch("security-advisories")).to include(
      "dependency-name" => "rails", "affected-versions" => ["< 1.13.4"],
      "patched-versions" => ["1.13.4"], "unaffected-versions" => []
    )
  end

  context "with single pull request refresh" do
    let(:dependency_names) { ["rails"] }

    it "sets refresh dependency fields" do
      expect(job).to include("dependencies" => ["rails"], "updating-a-pull-request" => true)
    end

    context "with ignore rules bypass" do
      let(:ignore_rules) { true }

      it "removes all ignore conditions only" do
        expect(job).to include("allowed-updates" => [{ "dependency-type" => "direct" }], "ignore-conditions" => [])
      end
    end
  end

  context "with grouped pull request refresh" do
    let(:dependency_names) { %w[rails rack] }
    let(:dependency_group_to_refresh) { "production-minor-patch" }

    it "sets group refresh fields" do
      expect(job).to include(
        "dependencies" => %w[rails rack], "dependency-group-to-refresh" => "production-minor-patch"
      )
    end
  end

  context "with open ungrouped merge request" do
    before { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }

    it "builds existing pull request dependencies" do
      expect(job.fetch("existing-pull-requests")).to contain_exactly([existing_dependency])
    end
  end

  context "with open grouped merge request" do
    before do
      create(
        :merge_request, project: project, job: update_job, main_dependency: "rails", dependency_group_name: group_name
      )
    end

    let(:group_name) { "production-minor-patch" }

    it "builds existing group pull request dependencies" do
      expect(job.fetch("existing-group-pull-requests")).to contain_exactly(
        "dependency-group-name" => group_name, "dependencies" => [existing_dependency]
      )
    end
  end

  context "with security updates only" do
    let(:security_updates_only) { true }

    it "sets the security update flag" do
      expect(job.fetch("security-updates-only")).to be(true)
    end
  end
end
