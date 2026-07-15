# frozen_string_literal: true

describe Update::Callbacks::CreatePullRequest, :integration do
  subject(:callback) { described_class.call(run: run, payload: payload) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalized_payload("create_pull_request") }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:branch_name) { "dependabot-bundler-rails-7.1.0" }
  let(:branch_namer) { instance_double(Dependabot::PullRequestCreator::BranchNamer, new_branch_name: branch_name) }
  let(:gitlab) { instance_double(Gitlab::Client, merge_request: gitlab_mr) }
  let(:gitlab_mr) do
    Gitlab::ObjectifiedHash.new(
      iid: existing_merge_request.iid,
      commit_message: existing_merge_request.commit_message,
      has_conflicts: true,
      head_pipeline: { status: "success" }
    )
  end

  before do
    allow(Dependabot::PullRequestCreator::BranchNamer).to receive(:new).and_return(branch_namer)
    allow(Gitlab::ClientWithRetry).to receive(:client) { gitlab }
    allow(Gitlab::MergeRequest::Creator).to receive(:call)
    allow(Gitlab::MergeRequest::Updater).to receive(:call)
  end

  it "builds a change and delegates merge request creation" do
    callback

    expect(Gitlab::MergeRequest::Creator).to have_received(:call).with(
      mr_context: instance_of(Gitlab::MergeRequest::Context),
      run: run
    )
    expect(Gitlab::MergeRequest::Updater).not_to have_received(:call)
  end

  context "with an existing merge request for the generated branch" do
    let!(:existing_merge_request) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        branch: branch_name,
        update_from: "7.0.0",
        update_to: "7.1.0"
      )
    end

    it "updates the existing merge request from the create callback" do
      callback

      expect(gitlab).to have_received(:merge_request).with(project.name, existing_merge_request.iid)
      expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(
        mr_context: instance_of(Gitlab::MergeRequest::Context),
        run: run,
        merge_request: gitlab_mr,
        force_update: true
      )
      expect(Gitlab::MergeRequest::Creator).not_to have_received(:call)
    end
  end

  context "with an existing merge request on another branch" do
    before do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        branch: "dependabot-bundler-rails-7.0.1",
        update_from: "7.0.0",
        update_to: "7.0.1"
      )
    end

    it "creates a new merge request for the generated branch" do
      callback

      expect(Gitlab::MergeRequest::Creator).to have_received(:call).with(
        mr_context: instance_of(Gitlab::MergeRequest::Context),
        run: run
      )
      expect(Gitlab::MergeRequest::Updater).not_to have_received(:call)
    end
  end

  context "with standalone mode", :standalone do
    let(:gitlab) { instance_double(Gitlab::Client, merge_requests: [remote_merge_request]) }
    let(:remote_merge_request) do
      Gitlab::ObjectifiedHash.new(
        id: 142,
        iid: 42,
        state: "opened",
        title: "Bump rails from 7.0.0 to 7.1.0"
      )
    end

    it "updates a remote merge request found by source and target branches" do
      callback

      expect(gitlab).to have_received(:merge_requests).with(
        project.name, source_branch: branch_name, target_branch: nil, state: "all"
      )
      expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(
        mr_context: instance_of(Gitlab::MergeRequest::Context), run: run,
        merge_request: remote_merge_request, force_update: true
      )
      expect(Gitlab::MergeRequest::Creator).not_to have_received(:call)
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
