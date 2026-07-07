# frozen_string_literal: true

describe Gitlab::MergeRequest::Finder, :integration do
  subject(:merge_request) do
    described_class.call(
      project: project,
      run: run,
      mr_context: mr_context,
      vulnerability_context: vulnerability_context
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/java_*") }
  let(:run) do
    create(
      :update_run,
      :running,
      job: update_job,
      dependency_group_to_refresh: dependency_group_to_refresh,
      target_merge_request: target_merge_request
    )
  end
  let(:dependency_group_to_refresh) { nil }
  let(:target_merge_request) { nil }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_name) { "create_pull_request" }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) do
    { package_ecosystem: "bundler", package_manager: "bundler", directory: "/java_*", branch: "main" }
  end
  let(:mr_context) { Gitlab::MergeRequest::Context.new(project: project, config_entry: config_entry, change: change) }
  let(:vulnerability_context) do
    Gitlab::Vulnerabilities::DependenciesContext.new(config_entry: config_entry, dependencies: mr_context.dependencies)
  end

  before do
    create_merge_request("/java_2")
  end

  it "finds an ungrouped merge request by main dependency and dependency directory" do
    expected_mr = create_merge_request("/")

    expect(merge_request).to eq(expected_mr)
  end

  context "with target merge request stored on the run" do
    let(:target_merge_request) { create_merge_request("/java_1") }

    it "returns the exact targeted merge request" do
      expect(merge_request).to eq(target_merge_request)
    end
  end

  context "with grouped change" do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }

    it "finds a grouped merge request by group name" do
      grouped_mr = create(
        :merge_request,
        project: project,
        job: update_job,
        dependency_group_name: "production-minor-patch",
        main_dependency: "production-minor-patch"
      )

      expect(merge_request).to eq(grouped_mr)
    end
  end

  context "without a matching merge request" do
    it "returns nil" do
      expect(merge_request).to be_nil
    end
  end

  def create_merge_request(directory)
    create(
      :merge_request,
      project: project,
      job: update_job,
      main_dependency: "rails",
      dependency_file_dir: directory,
      dependency_changes: [{ "name" => "rails", "version" => "7.1.0", "directory" => directory }]
    )
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
