# frozen_string_literal: true

describe Updater::Callbacks::ClosePullRequest, :integration do
  subject(:callback) { described_class.call(run_store: run_store, run: run, payload: payload) }

  let(:run_store) { Updater::RunStore.instance }
  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) do
    create(:update_run, :running, job: update_job, dependency_group_to_refresh: dependency_group_to_refresh)
  end
  let(:dependency_group_to_refresh) { nil }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_name) { "close_pull_request" }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }

  before do
    allow(Gitlab::MergeRequest::Close).to receive(:call)
  end

  after { Updater::RunStore.reset! }

  it "delegates merge request close" do
    callback

    expect(Gitlab::MergeRequest::Close).to have_received(:call).with(
      project: project, config_entry: include(package_ecosystem: "bundler"), change: instance_of(Gitlab::MergeRequest::Change),
      run: run
    )
  end

  context "with known grouped close reasons" do
    let(:dependency_group_to_refresh) { "production-minor-patch" }
    let(:fixture_name) { "grouped_close_pull_request" }

    it "accepts dependency_group_empty" do
      callback

      expect(Gitlab::MergeRequest::Close).to have_received(:call).with(
        hash_including(change: have_attributes(reason: "dependency_group_empty"))
      )
    end

    context "with dependencies_changed" do
      let(:fixture_name) { "grouped_dependencies_changed_close_pull_request" }

      it "accepts the reason" do
        callback

        expect(Gitlab::MergeRequest::Close).to have_received(:call).with(
          hash_including(change: have_attributes(reason: "dependencies_changed"))
        )
      end
    end

    context "with dependencies_removed" do
      let(:fixture_name) { "grouped_dependencies_removed_close_pull_request" }

      it "accepts the reason" do
        callback

        expect(Gitlab::MergeRequest::Close).to have_received(:call).with(
          hash_including(change: have_attributes(reason: "dependencies_removed"))
        )
      end
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
