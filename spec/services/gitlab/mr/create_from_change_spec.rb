# frozen_string_literal: true

describe Gitlab::Mr::CreateFromChange, :integration do
  subject(:created_mr) { described_class.call(project: project, config_entry: config_entry, change: change, run: run) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { JSON.parse(fixture_path.read).fetch("data") }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json") }
  let(:change) { Gitlab::Mr::Change.new(payload: payload, run: run) }
  let(:config_entry) do
    {
      package_ecosystem: "bundler", directory: "/", branch: "main", auto_approve: true,
      auto_merge: { squash: false }, unsubscribe_from_mr: true
    }
  end
  let(:pr_creator) { instance_double(Dependabot::PullRequestCreator, gitlab_creator: gitlab_creator) }
  let(:gitlab_creator) do
    instance_double(
      Dependabot::PullRequestCreator::Gitlab,
      create: gitlab_mr,
      branch_name: branch_name,
      commit_message: change.commit_message
    )
  end
  let(:gitlab_mr) { Gitlab::ObjectifiedHash.new(id: mr_id, iid: mr_iid, web_url: "mr-url", project_id: project.id) }
  let(:mr_id) { Faker::Number.unique.number(digits: 10) }
  let(:mr_iid) { Faker::Number.unique.number(digits: 5) }
  let(:branch_name) { "dependabot-bundler-rails-7.1.0" }
  let(:gitlab) do
    instance_double(
      Gitlab::Client, approve_merge_request: true, accept_merge_request: true,
                      unsubscribe_from_merge_request: true
    )
  end
  let(:upstream_creator_args) do
    {
      base_commit: change.base_commit_sha,
      dependencies: all(be_a(Dependabot::Dependency)),
      files: all(be_a(Dependabot::DependencyFile)),
      credentials: all(be_a(Dependabot::Credential))
    }
  end

  before do
    allow(Dependabot::PullRequestCreator).to receive(:new).and_return(pr_creator)
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
  end

  it "delegates merge request creation to upstream creator" do
    created_mr

    expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(upstream_creator_args))
    expect(gitlab_creator).to have_received(:create)
  end

  it "persists merge request metadata and records the run", :aggregate_failures do
    expect(created_mr).to have_attributes(iid: mr_iid, main_dependency: "rails", branch: branch_name)
    expect(created_mr.dependency_changes).to eq(change.dependencies)
    expect(run.reload.merge_requests).to include(created_mr)
  end

  it "approves when configured" do
    created_mr

    expect(gitlab).to have_received(:approve_merge_request).with(project.id.to_s, mr_iid)
  end

  it "accepts and unsubscribes when configured", :aggregate_failures do
    created_mr

    expect(gitlab).to have_received(:accept_merge_request).with(
      project.id.to_s, mr_iid, merge_when_pipeline_succeeds: true, squash: false
    )
    expect(gitlab).to have_received(:unsubscribe_from_merge_request).with(project.id.to_s, mr_iid)
  end
end
