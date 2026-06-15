# frozen_string_literal: true

describe Gitlab::MergeRequest::CloseSuperseded, :integration do
  subject(:close_superseded) do
    described_class.call(
      project: project,
      config_entry: config_entry,
      change: change,
      new_merge_request: new_merge_request
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalizer.deep_kebab_to_snake(JSON.parse(fixture_path.read).fetch("data")) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json") }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) { { package_ecosystem: "bundler", directory: "/" } }
  let(:new_merge_request) { Gitlab::ObjectifiedHash.new(iid: 99, web_url: "new-mr-url") }

  before do
    allow(Gitlab::BranchRemover).to receive(:call)
    allow(Gitlab::MergeRequest::Commenter).to receive(:call)
  end

  context "with an older open merge request for the same dependency update" do
    let!(:superseded_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        update_from: "7.0.0",
        update_to: "7.0.1",
        dependency_file_dir: "/"
      )
    end

    it "closes the old merge request with a superseded comment", :aggregate_failures do
      close_superseded

      expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.branch)
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name,
        superseded_mr.iid,
        "This merge request has been superseded by new-mr-url"
      )
      expect(superseded_mr.reload.state).to eq("closed")
    end
  end

  context "with an older open merge request for another dependency" do
    let!(:other_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rack",
        update_from: "7.0.0",
        update_to: "3.0.0",
        dependency_file_dir: "/"
      )
    end

    it "keeps the unrelated merge request open" do
      close_superseded

      expect(other_mr.reload.state).to eq("opened")
    end
  end

  context "with a grouped dependency update" do
    let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/grouped_create_pull_request.json") }
    let!(:grouped_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "production-minor-patch",
        dependency_group_name: "production-minor-patch",
        update_from: "7.0.0, 2.2.0",
        update_to: "7.0.1, 2.3.0",
        dependency_file_dir: "/"
      )
    end

    it "closes the matching group merge request" do
      close_superseded

      expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, grouped_mr.branch)
    end
  end
end
