# frozen_string_literal: true

describe Gitlab::MergeRequest::Updater, :integration do
  subject(:updated_mr) do
    described_class.call(
      mr_context: mr_context,
      run: run,
      merge_request: gitlab_mr,
      force_update: force_update
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run) { create(:update_run, :running, job: update_job, dependency_group_to_refresh: dependency_group_to_refresh) }
  let(:dependency_group_to_refresh) { nil }
  let(:force_update) { false }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_name) { "update_pull_request" }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) do
    {
      package_ecosystem: "bundler",
      package_manager: "bundler",
      directories: ["/"],
      branch: "main",
      rebase_strategy: { strategy: rebase_strategy, on_failed_pipeline: on_failed_pipeline }
    }
  end
  let(:mr_context) { Gitlab::MergeRequest::Context.new(project: project, config_entry: config_entry, change: change) }
  let!(:merge_request) do
    create(:merge_request, project: project, job: update_job, main_dependency: "rails")
  end
  let(:old_commit_sha) { "82946d7483fa4816baaf5a997b3a82b6a03a2087" }
  let(:pr_updater) { instance_double(Dependabot::PullRequestUpdater, update: true) }
  let(:rebase_strategy) { Dependabot::Options::Rebase::AUTO }
  let(:on_failed_pipeline) { nil }
  let(:conflicts) { true }
  let(:pipeline_status) { "success" }
  let(:gitlab_mr) do
    Gitlab::ObjectifiedHash.new(
      "iid" => merge_request.iid,
      "has_conflicts" => conflicts,
      "head_pipeline" => { "status" => pipeline_status },
      "sha" => old_commit_sha
    )
  end
  let(:gitlab) { instance_double(Gitlab::Client, rebase_merge_request: true) }
  let(:upstream_updater_args) do
    {
      base_commit: change.base_commit_sha,
      old_commit: old_commit_sha,
      pull_request_number: merge_request.iid,
      files: all(be_a(Dependabot::DependencyFile))
    }
  end

  before do
    allow(Dependabot::PullRequestUpdater).to receive(:new).and_return(pr_updater)
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
  end

  it "delegates update to upstream updater and records the affected merge request", :aggregate_failures do
    expect(updated_mr).to eq(merge_request)
    expect(Dependabot::PullRequestUpdater).to have_received(:new).with(hash_including(upstream_updater_args))
    expect(run.reload.merge_requests).to include(merge_request)
    expect(run.merge_request_results.reload.sole).to be_updated
  end

  context "with rebase strategy none" do
    let(:rebase_strategy) { Dependabot::Options::Rebase::NONE }

    it "skips merge request update" do
      expect(updated_mr).to be_nil
      expect_mr_skipped
    end
  end

  context "with rebase strategy auto and no conflicts" do
    let(:conflicts) { false }

    it "skips merge request update" do
      expect(updated_mr).to be_nil
      expect_mr_skipped
    end

    context "with force update" do
      let(:force_update) { true }

      it "updates the merge request from a generated change" do
        expect(updated_mr).to eq(merge_request)
        expect(Dependabot::PullRequestUpdater).to have_received(:new).with(hash_including(upstream_updater_args))
      end
    end
  end

  context "with rebase strategy all and no conflicts" do
    let(:rebase_strategy) { Dependabot::Options::Rebase::ALL }
    let(:conflicts) { false }

    it "rebases merge request" do
      expect(updated_mr).to eq(gitlab_mr)
      expect_mr_rebased
    end
  end

  context "with failed pipeline rebase option" do
    let(:on_failed_pipeline) { true }
    let(:conflicts) { false }
    let(:pipeline_status) { "failed" }

    it "rebases merge request" do
      expect(updated_mr).to eq(gitlab_mr)
      expect_mr_rebased
    end
  end

  context "with grouped update" do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let!(:merge_request) do
      create(:merge_request, project: project, job: update_job, dependency_group_name: "production-minor-patch")
    end

    it "records the grouped merge request" do
      expect(updated_mr).to eq(merge_request)
    end
  end

  context "with standalone mode", :standalone do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let(:force_update) { true }
    let(:gitlab_mr) do
      Gitlab::ObjectifiedHash.new(
        id: 987_654_321,
        iid: 42,
        web_url: "https://gitlab.example.com/project/-/merge_requests/42",
        source_branch: "dependabot/bundler/group",
        target_branch: "main",
        has_conflicts: true,
        sha: old_commit_sha
      )
    end

    it "persists current changed scope on the transient result record", :aggregate_failures do
      expect(updated_mr.changed_directories).to eq(["/api", "/web"])
      expect(updated_mr.job).to eq(run.job)
    end
  end

  def expect_mr_skipped
    expect(Dependabot::PullRequestUpdater).not_to have_received(:new)
    expect(gitlab).not_to have_received(:rebase_merge_request)
  end

  def expect_mr_rebased
    expect(gitlab).to have_received(:rebase_merge_request).with(project.name, merge_request.iid)
    expect(Dependabot::PullRequestUpdater).not_to have_received(:new)
    expect(run.merge_request_results.reload.sole).to be_updated
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
