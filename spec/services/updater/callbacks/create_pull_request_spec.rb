# frozen_string_literal: true

describe Updater::Callbacks::CreatePullRequest, :integration do
  subject(:callback) { described_class.call(run: run, payload: payload) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/") }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalized_payload("create_pull_request") }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:existing_merge_request) { nil }

  before do
    allow(Gitlab::MergeRequest::FindForChange).to receive(:call).and_return(existing_merge_request)
    allow(Gitlab::MergeRequest::CreateFromChange).to receive(:call)
    allow(Gitlab::MergeRequest::UpdateFromChange).to receive(:call)
  end

  it "builds a change and delegates merge request creation" do
    callback

    expect(Gitlab::MergeRequest::CreateFromChange).to have_received(:call).with(
      project: project, config_entry: include(package_ecosystem: "bundler"), change: instance_of(Gitlab::MergeRequest::Change),
      run: run, newer_version_update: false
    )
    expect(Gitlab::MergeRequest::UpdateFromChange).not_to have_received(:call)
  end

  context "with an existing merge request for the change" do
    let(:existing_merge_request) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        update_from: "7.0.0",
        update_to: "7.1.0"
      )
    end

    it "updates the existing merge request from the create callback" do
      callback

      expect(Gitlab::MergeRequest::UpdateFromChange).to have_received(:call).with(
        project: project,
        config_entry: include(package_ecosystem: "bundler"),
        change: instance_of(Gitlab::MergeRequest::Change),
        run: run,
        merge_request: existing_merge_request,
        force_update: true
      )
      expect(Gitlab::MergeRequest::CreateFromChange).not_to have_received(:call)
    end

    context "with a newer generated update" do
      before { existing_merge_request.update!(update_to: "7.0.1") }

      it "creates a new merge request instead of retitling the old one" do
        callback

        expect(Gitlab::MergeRequest::CreateFromChange).to have_received(:call).with(
          project: project,
          config_entry: include(package_ecosystem: "bundler"),
          change: instance_of(Gitlab::MergeRequest::Change),
          run: run,
          newer_version_update: true
        )
        expect(Gitlab::MergeRequest::UpdateFromChange).not_to have_received(:call)
      end
    end
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
