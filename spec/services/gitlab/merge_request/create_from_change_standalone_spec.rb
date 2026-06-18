# frozen_string_literal: true

RSpec.describe Gitlab::MergeRequest::CreateFromChange, :standalone do
  subject(:created_mr) { described_class.call(project: project, config_entry: config_entry, change: change, run: run) }

  let(:project) { Project.create!(name: "test-repo") }
  let(:job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/", name: "main") }
  let(:run) { create(:update_run, :running, id: 1, job: job) }
  let(:payload) { normalizer.deep_kebab_to_snake(JSON.parse(fixture_path.read).fetch("data")) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json") }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) do
    {
      package_ecosystem: "bundler", package_manager: "bundler", name: "main", directory: "/", branch: "main"
    }
  end
  let(:pr_creator) { instance_double(Dependabot::PullRequestCreator, gitlab_creator: gitlab_creator) }
  let(:gitlab_creator) do
    instance_double(
      Dependabot::PullRequestCreator::Gitlab,
      branch_name: branch_name,
      commit_message: change.commit_message,
      create: gitlab_mr
    )
  end
  let(:gitlab_mr) { Gitlab::ObjectifiedHash.new(id: 10, iid: 1, web_url: "mr-url", project_id: 11) }
  let(:branch_name) { "dependabot-bundler-rails-7.1.0" }
  let(:closed_merge_requests) { [Gitlab::ObjectifiedHash.new(iid: 1)] }
  let(:gitlab) { instance_double(Gitlab::Client, merge_requests: closed_merge_requests) }

  before do
    Standalone::Database.reset!
    allow(Vulnerability).to receive(:active_vulnerability).and_return([])
    allow(Dependabot::PullRequestCreator).to receive(:new).and_return(pr_creator)
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
  end

  after { Standalone::Database.cleanup! }

  it "checks GitLab for closed merge requests and skips creation" do
    expect(created_mr).to be_nil
    expect(gitlab).to have_received(:merge_requests).with(
      project.name,
      source_branch: branch_name,
      target_branch: "main",
      state: "closed"
    )
    expect(gitlab_creator).not_to have_received(:create)
  end

  context "without a closed merge request" do
    let(:closed_merge_requests) { [] }

    it "persists the merge request in SQLite", :aggregate_failures do
      expect(created_mr).to have_attributes(iid: 1, web_url: "mr-url", branch: branch_name)
      expect(created_mr).to be_persisted
      expect(run.merge_requests.reload).to include(created_mr)
    end
  end
end
