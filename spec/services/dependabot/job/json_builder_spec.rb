# frozen_string_literal: true

describe Dependabot::Job::JsonBuilder, :integration do
  subject(:payload) do
    described_class.call(context: context, repo_contents_path: repo_contents_path)
  end

  let!(:project) { create(:project, jobs_enabled: false) }
  let!(:update_job) do
    create(:update_job, project: project, name: "main", package_ecosystem: "bundler", directory: "/")
  end

  let(:job) { payload.fetch("job") }
  let(:context) { Dependabot::Job::Context::Service.new(run_id: run.id) }
  let(:repo_contents_path) { "/tmp/dependabot/repo-contents" }
  let(:dependency_names) { [] }
  let(:dependency_group_to_refresh) { nil }
  let(:run_name) { Update::Run::VERSION_UPDATE }
  let(:security_updates_only) { false }
  let(:ignore_rules) { false }
  let(:target_merge_request) { nil }
  let(:run) do
    create(
      :update_run,
      :running,
      job: update_job,
      name: run_name,
      dependency_names: dependency_names,
      dependency_group_to_refresh: dependency_group_to_refresh,
      target_merge_request: target_merge_request,
      ignore_rules: ignore_rules,
      security_updates_only: security_updates_only
    )
  end

  let(:config_entry) do
    {
      package_manager: "bundler", package_ecosystem: "bundler", name: "main", directory: "/", branch: "main",
      allow: [{ dependency_type: "direct" }],
      ignore: [ignore_rule, rack_ignore_rule],
      groups: dependency_groups,
      cooldown: cooldown,
      registries: ["npm"], reject_external_code: false, versioning_strategy: "widen", vendor: false,
      commit_message_options: commit_message_options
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

  let(:dependency_groups) do
    [
      {
        name: "production-minor-patch", :"applies-to" => "version-updates",
        rules: {
          patterns: ["*"], :"exclude-patterns" => ["ignored-*"], :"dependency-type" => "production",
          :"update-types" => %w[minor patch], :"group-by" => "dependency-name"
        }
      }
    ]
  end

  let(:group_rules) do
    {
      "patterns" => ["*"], "exclude-patterns" => ["ignored-*"], "dependency-type" => "production",
      "update-types" => %w[minor patch], "group-by" => "dependency-name"
    }
  end

  let(:cooldown) { { default_days: 7, semver_major_days: 14, include: ["*"], exclude: ["test-dep"] } }
  let(:commit_message_options) do
    {
      prefix: "dep", prefix_development: "dep-dev", include_scope: "scope", trailers: { "Changelog" => "deps" }
    }
  end
  let(:registries) do
    { "npm" => { "type" => "npm_registry", "url" => "https://npm.pkg.github.com", "token" => "${{NPM_TOKEN}}" } }
  end
  let(:existing_dependency) do
    { "dependency-name" => "rails", "dependency-version" => "test-0.2.0", "directory" => "/" }
  end

  let!(:rails_vulnerability) { create(:vulnerability, package: "rails") }

  before do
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

  it "builds the GitLab source", :aggregate_failures do
    expect(job.fetch("source")).to include(
      "provider" => "gitlab", "repo" => project.name, "directories" => [update_job.directory],
      "api-endpoint" => "#{AppConfig.gitlab_url}/api/v4", "hostname" => URI(AppConfig.gitlab_url).host
    )
    expect(job.fetch("source")).not_to have_key("directory")
  end

  context "with standalone directories configuration" do
    let(:context) do
      Dependabot::Job::Context::Standalone.new(
        project_name: project.name,
        package_ecosystem: "bundler",
        directory: nil,
        config_name: "main"
      )
    end

    let(:standalone_configuration) do
      build(:configuration, project_name: project.name, config_yaml: standalone_config_yaml)
    end

    let(:standalone_config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            name: main
            directories:
              - "/app"
              - "/frontend"
            schedule:
              interval: weekly
      YAML
    end

    before do
      allow(Dependabot::Config::Fetcher).to receive(:call).with(project.name).and_return(standalone_configuration)
      allow(Github::Vulnerabilities::LocalStore).to receive(:call).with("bundler").and_return([])
    end

    it "builds a multi-directory source", :aggregate_failures do
      expect(job.fetch("source")).to include("directories" => ["/app", "/frontend"])
      expect(job.fetch("source")).not_to have_key("directory")
    end
  end

  it "combines source and selected registry credentials as job metadata" do
    expect(job.fetch("credentials-metadata")).to include(
      include("type" => "git_source", "host" => URI(AppConfig.gitlab_url).host),
      include("type" => "npm_registry", "url" => "https://npm.pkg.github.com")
    )
    expect(payload).not_to have_key("credentials")
  end

  it "builds actual job JSON from test data that satisfies the updater job schema" do
    result = Schemas::ValidationResult.new(JSONSchemer.schema(Schemas.updater_job_schema).validate(payload))

    expect(result).to be_success, result.error_message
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

  context "without dependency groups" do
    let(:dependency_groups) { nil }

    it "sets an empty dependency groups array" do
      expect(job.fetch("dependency-groups")).to eq([])
    end
  end

  it "builds cooldown options" do
    expect(job.fetch("cooldown")).to eq(
      "default-days" => 7, "semver-major-days" => 14, "include" => ["*"], "exclude" => ["test-dep"]
    )
  end

  it "builds upstream commit message options" do
    expect(job.fetch("commit-message-options")).to eq(
      "prefix" => "dep", "prefix-development" => "dep-dev", "include-scope" => true
    )
  end

  it "builds security advisories" do
    expect(job.fetch("security-advisories")).to include(
      "dependency-name" => "rails", "affected-versions" => ["< 1.13.4"],
      "patched-versions" => ["1.13.4"], "unaffected-versions" => []
    )
  end

  context "when advisory filtering returns a subset" do
    before do
      create(:vulnerability, package: "rack")
      allow(Dependabot::Job::SecurityAdvisoryFilter).to receive(:call).and_return([rails_vulnerability])
    end

    it "serializes filtered security advisories" do
      expect(job.fetch("security-advisories")).to contain_exactly(include("dependency-name" => "rails"))
    end
  end

  context "with single pull request refresh" do
    let(:dependency_names) { ["rails"] }
    let(:run_name) { Update::Run::MERGE_REQUEST_UPDATE }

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

  context "with targeted pull request refresh for wildcard config" do
    let!(:update_job) do
      create(:update_job, project: project, name: "main", package_ecosystem: "bundler", directory: "/java_*")
    end
    let(:config_entry) { super().merge(directory: "/java_*") }
    let(:dependency_names) { ["rails"] }
    let(:target_existing_dependency) do
      { "dependency-name" => "rails", "dependency-version" => "test-0.2.0", "directory" => "/java_1" }
    end
    let(:target_merge_request) { create_target_merge_request("/java_1", "test-0.2.0") }
    let(:run_name) { Update::Run::MERGE_REQUEST_UPDATE }

    before { create_target_merge_request("/java_2", "test-0.3.0") }

    it "uses target merge request metadata only", :aggregate_failures do
      expect(job.fetch("source")).to include("directories" => ["/java_1"])
      expect(job.fetch("existing-pull-requests")).to contain_exactly(
        "pr-number" => target_merge_request.iid,
        "dependencies" => [target_existing_dependency]
      )
    end
  end

  context "with grouped pull request refresh" do
    let(:dependency_names) { %w[rails rack] }
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let(:run_name) { Update::Run::GROUPED_MERGE_REQUEST_UPDATE }

    it "sets group refresh fields" do
      expect(job).to include(
        "dependencies" => %w[rails rack], "dependency-group-to-refresh" => "production-minor-patch"
      )
    end
  end

  context "with open ungrouped merge request" do
    let!(:mr) { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }
    let(:dependency_names) { %w[rails] }

    it "hides existing pull requests during normal update runs" do
      expect(job.fetch("existing-pull-requests")).to be_empty
    end

    context "with targeted pull request refresh" do
      let(:run_name) { Update::Run::MERGE_REQUEST_UPDATE }

      it "builds existing pull request dependencies" do
        expect(job.fetch("existing-pull-requests")).to include({
          "pr-number" => mr.iid, "dependencies" => [existing_dependency]
        })
      end
    end
  end

  context "with open grouped merge request" do
    before do
      create(
        :merge_request, project: project, job: update_job, main_dependency: "rails", dependency_group_name: group_name
      )
    end

    let(:group_name) { "production-minor-patch" }

    it "hides existing group pull requests during normal update runs" do
      expect(job.fetch("existing-group-pull-requests")).to be_empty
    end

    context "with targeted pull request refresh" do
      let(:run_name) { Update::Run::GROUPED_MERGE_REQUEST_UPDATE }

      it "builds existing group pull request dependencies" do
        expect(job.fetch("existing-group-pull-requests")).to contain_exactly(
          "dependency-group-name" => group_name, "dependencies" => [existing_dependency]
        )
      end
    end
  end

  def create_target_merge_request(directory, version)
    create(
      :merge_request,
      project: project,
      job: update_job,
      main_dependency: "rails",
      directory: "/java_*",
      dependency_file_dir: directory,
      dependency_changes: [{ "name" => "rails", "version" => version, "directory" => directory }]
    )
  end

  context "with security updates only" do
    let(:security_updates_only) { true }

    it "sets the security update flag" do
      expect(job.fetch("security-updates-only")).to be(true)
    end

    context "with dependency targets for new security pull requests" do
      let(:dependency_names) { ["rails"] }

      it "does not mark the job as updating an existing pull request", :aggregate_failures do
        expect(job).to include("dependencies" => ["rails"], "updating-a-pull-request" => false)
        expect(job.fetch("allowed-updates")).to eq([{ "dependency-type" => "all" }])
        expect(job.fetch("security-advisories").pluck("dependency-name").uniq).to eq(["rails"])
      end
    end
  end
end
