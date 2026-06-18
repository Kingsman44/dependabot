# frozen_string_literal: true

describe Dependabot::Job::JsonWriter do
  subject(:write_json) { described_class.call }

  let(:directory) { Rails.root.join("tmp/spec-job-json") }
  let(:job_path) { directory.join("job.json").to_s }
  let(:token_path) { directory.join("job-token").to_s }
  let(:encrypted_token) { EncryptHelper.encrypt_deterministic("job-token") }
  let(:context) { instance_double(Dependabot::Job::Context::Service) }
  let(:repo_contents_path) { "/tmp/dependabot/repo-contents" }
  let(:env) do
    {
      "DEPENDABOT_API_URL" => "http://localhost:3000/api/internal",
      "DEPENDABOT_JOB_ID" => "123",
      "DEPENDABOT_JOB_PATH" => job_path,
      "DEPENDABOT_JOB_TOKEN_FILE" => token_path,
      "DEPENDABOT_REPO_CONTENTS_PATH" => repo_contents_path,
      "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => encrypted_token
    }
  end

  before do
    FileUtils.rm_rf(directory)
    allow(Dependabot::Job::Context::Service).to receive(:new).with(run_id: "123").and_return(context)
    allow(Dependabot::Job::JsonBuilder).to receive(:call).and_return({ "job" => { "id" => "123" } })
  end

  after { FileUtils.rm_rf(directory) }

  around do |example|
    with_env(env) { example.run }
  end

  it "writes job json and decrypted token", :aggregate_failures do
    write_json

    expect(File.read(token_path)).to eq("job-token")
    expect(JSON.parse(File.read(job_path))).to eq("job" => { "id" => "123" })
    expect(Dependabot::Job::JsonBuilder).to have_received(:call).with(
      context: context,
      repo_contents_path: repo_contents_path
    )
  end

  context "with standalone mode" do
    before do
      allow(AppConfig).to receive(:standalone?).and_return(true)
    end

    it "writes job json and decrypted token with the service context", :aggregate_failures do
      write_json

      expect(File.read(token_path)).to eq("job-token")
      expect(JSON.parse(File.read(job_path))).to eq("job" => { "id" => "123" })
      expect(Dependabot::Job::Context::Service).to have_received(:new).with(run_id: "123")
    end
  end
end
