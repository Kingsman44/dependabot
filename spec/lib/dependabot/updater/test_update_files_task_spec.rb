# frozen_string_literal: true

require "dependabot/updater/test_update_files_task"

RSpec.describe Dependabot::Updater::TestUpdateFilesTask do
  let(:api_client) { instance_double(Dependabot::Updater::ApiClient) }
  let(:job_path) { file_fixture("updater/job.json") }

  before do
    allow(Dependabot::Updater::ApiClient).to receive(:call).and_return(api_client)
    allow(api_client).to receive(:record_ecosystem_versions)
    allow(api_client).to receive(:update_dependency_list)
    allow(api_client).to receive(:record_ecosystem_meta)
    allow(api_client).to receive(:mark_as_processed)
  end

  it "posts the minimal callback sequence" do
    with_env("DEPENDABOT_JOB_PATH" => job_path.to_s) do
      described_class.call
    end

    expect(api_client).to have_received(:record_ecosystem_versions).with(ecosystem_versions: kind_of(Hash))
    expect(api_client).to have_received(:update_dependency_list).with(
      dependencies: kind_of(Array),
      dependency_files: kind_of(Array)
    )
    expect(api_client).to have_received(:record_ecosystem_meta).with(ecosystem_meta: kind_of(Hash))
    expect(api_client).to have_received(:mark_as_processed).with(base_commit_sha: kind_of(String))
  end
end
