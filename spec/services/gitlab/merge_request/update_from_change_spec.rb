# frozen_string_literal: true

describe Gitlab::MergeRequest::UpdateFromChange, :integration do
  subject(:updated_mr) do
    described_class.call(
      project: project,
      config_entry: config_entry,
      change: change,
      run: run,
      merge_request: target_merge_request,
      force_update: force_update
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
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
  let(:force_update) { false }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json") }
  let(:fixture_name) { "update_pull_request" }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) do
    {
      package_ecosystem: "bundler",
      directory: "/",
      branch: "main",
      rebase_strategy: { strategy: rebase_strategy, on_failed_pipeline: on_failed_pipeline }
    }
  end
  let!(:merge_request) { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }
  let(:old_commit) { merge_request.commit_message }
  let(:pr_updater) { instance_double(Dependabot::PullRequestUpdater, update: true) }
  let(:rebase_strategy) { Dependabot::Options::Rebase::AUTO }
  let(:on_failed_pipeline) { nil }
  let(:conflicts) { true }
  let(:pipeline_status) { "success" }
  let(:gitlab_mr) do
    Gitlab::ObjectifiedHash.new({
      "iid" => merge_request.iid,
      "has_conflicts" => conflicts,
      "head_pipeline" => { "status" => pipeline_status }
    })
  end
  let(:gitlab) { instance_double(Gitlab::Client, merge_request: gitlab_mr, rebase_merge_request: true) }
  let(:upstream_updater_args) do
    {
      base_commit: change.base_commit_sha,
      old_commit: old_commit,
      pull_request_number: merge_request.iid,
      files: all(be_a(Dependabot::DependencyFile))
    }
  end

  before do
    allow(Dependabot::PullRequestUpdater).to receive(:new).and_return(pr_updater)
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
  end

  it "delegates update to upstream updater and persists metadata", :aggregate_failures do
    expect(updated_mr).to eq(merge_request)
    expect(Dependabot::PullRequestUpdater).to have_received(:new).with(hash_including(upstream_updater_args))
    expect(updated_mr.reload.commit_message).to eq(change.commit_message)
  end

  context "with rebase strategy none" do
    let(:rebase_strategy) { Dependabot::Options::Rebase::NONE }

    it "skips merge request update" do
      expect(updated_mr).to eq(merge_request)
      expect_mr_skipped
    end
  end

  context "with rebase strategy auto and no conflicts" do
    let(:conflicts) { false }

    it "skips merge request update" do
      expect(updated_mr).to eq(merge_request)
      expect_mr_skipped
    end

    context "with force update" do
      let(:force_update) { true }
      let(:target_merge_request) { merge_request }

      it "updates the merge request from a generated change" do
        expected_args = upstream_updater_args

        expect(updated_mr).to eq(merge_request)
        expect(Dependabot::PullRequestUpdater).to have_received(:new).with(hash_including(expected_args))
      end
    end
  end

  context "with rebase strategy all and no conflicts" do
    let(:rebase_strategy) { Dependabot::Options::Rebase::ALL }
    let(:conflicts) { false }

    it "rebases merge request" do
      expect(updated_mr).to eq(merge_request)
      expect_mr_rebased
    end
  end

  context "with failed pipeline rebase option" do
    let(:on_failed_pipeline) { true }
    let(:conflicts) { false }
    let(:pipeline_status) { "failed" }

    it "rebases merge request" do
      expect(updated_mr).to eq(merge_request)
      expect_mr_rebased
    end
  end

  context "with target merge request" do
    let(:target_merge_request) do
      create(:merge_request, project: project, job: update_job, main_dependency: "rails",
                             dependency_file_dir: "/java_1")
    end
    let(:gitlab_mr) do
      Gitlab::ObjectifiedHash.new({
        "iid" => target_merge_request.iid,
        "has_conflicts" => conflicts,
        "head_pipeline" => { "status" => pipeline_status }
      })
    end

    it "finds the exact merge request stored on the run", :aggregate_failures do
      expect(updated_mr).to eq(target_merge_request)
      expect(Dependabot::PullRequestUpdater).to have_received(:new)
        .with(hash_including(pull_request_number: target_merge_request.iid))
    end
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

  def expect_mr_skipped
    expect(Dependabot::PullRequestUpdater).not_to have_received(:new)
    expect(gitlab).not_to have_received(:rebase_merge_request)
    expect(updated_mr.reload.commit_message).to eq(old_commit)
  end

  def expect_mr_rebased
    expect(gitlab).to have_received(:rebase_merge_request).with(project.name, merge_request.iid)
    expect(Dependabot::PullRequestUpdater).not_to have_received(:new)
    expect(updated_mr.reload.commit_message).to eq(old_commit)
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
