# frozen_string_literal: true

describe Updater::Callbacks::CreatePullRequest, :integration do
  subject(:callback) { described_class.call(run_store: run_store, run: run, payload: payload) }

  let(:run_store) { Updater::RunStore.instance }
  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalized_payload("create_pull_request") }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }

  before do
    allow(Gitlab::MergeRequest::CreateFromChange).to receive(:call)
  end

  after { Updater::RunStore.reset! }

  it "builds a change and delegates merge request creation" do
    callback

    expect(Gitlab::MergeRequest::CreateFromChange).to have_received(:call).with(
      project: project, config_entry: include(package_ecosystem: "bundler"), change: instance_of(Gitlab::MergeRequest::Change),
      run: run
    )
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
