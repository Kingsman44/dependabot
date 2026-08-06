# frozen_string_literal: true

describe Update::Callbacks::UpdatePullRequest, :integration do
  subject(:callback) { described_class.call(run: run, payload: payload) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run_name) { Update::Run::MERGE_REQUEST_UPDATE }
  let(:run) do
    create(
      :update_run,
      :running,
      name: run_name,
      job: update_job,
      target_merge_request: target_merge_request,
      dependency_group_to_refresh: dependency_group_to_refresh
    )
  end
  let(:target_merge_request) { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }
  let(:dependency_group_to_refresh) { nil }
  let(:fixture_name) { "update_pull_request" }
  let(:payload) { normalized_payload(fixture_name) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:gitlab_mr) { Gitlab::ObjectifiedHash.new(iid: target_merge_request&.iid, sha: "old-sha") }
  let(:gitlab) { instance_double(Gitlab::Client, merge_request: gitlab_mr) }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:client).and_return(gitlab)
    allow(Gitlab::MergeRequest::Updater).to receive(:call)
  end

  it "fetches the target merge request and delegates a forced update" do
    callback

    expect(gitlab).to have_received(:merge_request).with(project.name, target_merge_request.iid)
    expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(
      mr_context: instance_of(Gitlab::MergeRequest::Context),
      run: run,
      merge_request: gitlab_mr,
      force_update: true
    )
  end

  context "with a non-targeted update run" do
    let(:run_name) { Update::Run::VERSION_UPDATE }

    it "delegates an update without forcing it" do
      callback

      expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(hash_including(force_update: false))
    end
  end

  context "with a grouped update" do
    let(:run_name) { Update::Run::GROUPED_MERGE_REQUEST_UPDATE }
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }

    it "builds the change with the targeted dependency group" do
      callback

      expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(
        hash_including(
          mr_context: have_attributes(change: have_attributes(dependency_group_name: dependency_group_to_refresh))
        )
      )
    end

    it "delegates a forced update" do
      callback

      expect(Gitlab::MergeRequest::Updater).to have_received(:call).with(hash_including(force_update: true))
    end
  end

  context "without a target merge request" do
    let(:target_merge_request) { nil }

    it "raises a merge request not found error" do
      expect { callback }.to raise_error(
        Gitlab::MergeRequest::NotFoundError,
        "Target merge request for update not set in update run!"
      )
      expect(Gitlab::MergeRequest::Updater).not_to have_received(:call)
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
