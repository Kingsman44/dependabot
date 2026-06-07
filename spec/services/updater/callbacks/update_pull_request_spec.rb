# frozen_string_literal: true

describe Updater::Callbacks::UpdatePullRequest, :integration do
  subject(:callback) { described_class.call(run_store: run_store, run: run, payload: payload) }

  let(:run_store) { Updater::RunStore.instance }
  let(:project) { create(:project, jobs_enabled: false, config_yaml: config_yaml) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: package_ecosystem, directory: "/") }
  let(:run) do
    create(:update_run, :running, job: update_job, dependency_group_to_refresh: dependency_group_to_refresh)
  end
  let(:dependency_group_to_refresh) { nil }
  let(:package_ecosystem) { "bundler" }
  let(:payload) { normalized_payload(fixture_name) }
  let(:fixture_name) { "update_pull_request" }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
        - package-ecosystem: nuget
          directory: "/"
          schedule:
            interval: weekly
    YAML
  end

  before do
    allow(Gitlab::MergeRequest::UpdateFromChange).to receive(:call)
  end

  after { Updater::RunStore.reset! }

  it "delegates merge request updates" do
    callback

    expect(Gitlab::MergeRequest::UpdateFromChange).to have_received(:call).with(
      project: project,
      config_entry: include(package_ecosystem: package_ecosystem),
      change: instance_of(Gitlab::MergeRequest::Change),
      run: run
    )
  end

  context "with grouped Ruby update without dependency group payload" do
    let(:fixture_name) { "grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "production-minor-patch" }

    it "keeps dependency group from the run" do
      callback

      expect(Gitlab::MergeRequest::UpdateFromChange).to have_received(:call).with(
        hash_including(change: have_attributes(dependency_group_name: "production-minor-patch"))
      )
    end
  end

  context "with NuGet grouped update without dependency group payload" do
    let(:fixture_name) { "nuget_grouped_update_pull_request" }
    let(:dependency_group_to_refresh) { "nuget-production" }
    let(:package_ecosystem) { "nuget" }

    it "keeps dependency group from the run" do
      callback

      expect(Gitlab::MergeRequest::UpdateFromChange).to have_received(:call).with(
        hash_including(change: have_attributes(dependency_group_name: "nuget-production"))
      )
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
