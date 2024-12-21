# frozen_string_literal: true

require "tmpdir"

describe Dependabot::JobJsonCreator do
  subject(:job_json_path) do
    described_class.call(
      package_manager: package_manager,
      project_name: source.repo,
      branch: source.branch,
      directory: source.directory,
      allowed_updates: allowed_updates
    )
  end

  include_context "with dependabot helper"

  let(:allowed_updates) { { "update-type": "all" } }
  let(:path) { File.join(Dir.tmpdir, source.repo, "job.json") }
  let(:job_json) do
    {
      job: {
        "allowed-updates": allowed_updates,
        "package-manager": package_manager,
        experiments: {
          nuget_native_updater: true
        },
        source: {
          provider: "gitlab",
          repo: source.repo,
          directory: source.directory,
          branch: source.branch
        }
      }
    }.to_json
  end

  before do
    allow(File).to receive(:write).with(path, kind_of(String))
    allow(FileUtils).to receive(:mkdir_p).with(File.join(Dir.tmpdir, source.repo))
  end

  it "creates job json" do
    expect(job_json_path).to eq(path)
    expect(File).to have_received(:write).with(path, job_json)
  end
end
