# frozen_string_literal: true

describe Update::Callbacks::UpdatePullRequest, :integration do
  subject(:callback) { described_class.call(run: run, payload: payload) }

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalized_payload("update_pull_request") }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }

  it "is not implemented because create callbacks handle merge request updates" do
    expect { callback }.to raise_error(RuntimeError, "not implemented!")
  end

  def normalized_payload(fixture_name)
    path = Rails.root.join("spec/fixtures/updater/callbacks/#{fixture_name}.json")
    normalizer.deep_kebab_to_snake(JSON.parse(path.read).fetch("data"))
  end
end
