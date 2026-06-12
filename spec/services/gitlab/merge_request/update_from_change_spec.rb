# frozen_string_literal: true

describe Gitlab::MergeRequest::UpdateFromChange, :integration do
  subject(:updated_mr) { described_class.call(project: project, config_entry: config_entry, change: change, run: run) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job, dependency_group_to_refresh: dependency_group_to_refresh) }
  let(:dependency_group_to_refresh) { nil }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json") }
  let(:fixture_name) { "update_pull_request" }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) { { package_ecosystem: "bundler", directory: "/", branch: "main" } }
  let!(:merge_request) { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }
  let(:old_commit) { merge_request.commit_message }
  let(:pr_updater) { instance_double(Dependabot::PullRequestUpdater, update: true) }
  let(:upstream_updater_args) do
    {
      base_commit: change.base_commit_sha,
      old_commit: old_commit,
      pull_request_number: merge_request.iid,
      files: all(be_a(Dependabot::DependencyFile)),
      provider_metadata: { target_project_id: merge_request.project_id }
    }
  end

  before do
    allow(Dependabot::PullRequestUpdater).to receive(:new).and_return(pr_updater)
  end

  it "delegates update to upstream updater and persists metadata", :aggregate_failures do
    expect(updated_mr).to eq(merge_request)
    expect(Dependabot::PullRequestUpdater).to have_received(:new).with(hash_including(upstream_updater_args))
    expect(updated_mr.reload.commit_message).to eq(change.commit_message)
  end

  context "with grouped update" do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let!(:merge_request) do
      create(:merge_request, project: project, job: update_job, dependency_group_name: "production-minor-patch")
    end

    it "finds merge request by dependency group" do
      expect(updated_mr).to eq(merge_request)
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
