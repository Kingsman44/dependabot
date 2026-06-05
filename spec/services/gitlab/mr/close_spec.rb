# frozen_string_literal: true

describe Gitlab::Mr::Close, :integration do
  subject(:closed_mr) { described_class.call(project: project, config_entry: config_entry, change: change, run: run) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job, dependency_group_to_refresh: dependency_group_to_refresh) }
  let(:dependency_group_to_refresh) { nil }
  let(:payload) { JSON.parse(fixture_path.read).fetch("data") }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json") }
  let(:fixture_name) { "close_pull_request" }
  let(:change) { Gitlab::Mr::Change.new(payload: payload, run: run) }
  let(:config_entry) { { package_ecosystem: "bundler", directory: "/" } }
  let!(:merge_request) { create(:merge_request, project: project, job: update_job, main_dependency: "rails") }
  let(:gitlab) { instance_double(Gitlab::Client, update_merge_request: true) }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    allow(Gitlab::BranchRemover).to receive(:call)
  end

  it "closes merge request and removes branch", :aggregate_failures do
    expect(closed_mr).to eq(merge_request)
    expect(gitlab).to have_received(:update_merge_request).with(project.name, merge_request.iid, state_event: "close")
    expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, merge_request.branch)
    expect(merge_request.reload.state).to eq("closed")
  end

  context "when merge request is already closed" do
    before { merge_request.update!(state: "closed") }

    it "does not call GitLab again" do
      closed_mr

      expect(gitlab).not_to have_received(:update_merge_request)
    end
  end

  context "with grouped close" do
    let(:fixture_name) { "grouped_close_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let!(:merge_request) do
      create(:merge_request, project: project, job: update_job, dependency_group_name: "production-minor-patch")
    end

    it "finds merge request by dependency group" do
      expect(closed_mr).to eq(merge_request)
    end
  end
end
