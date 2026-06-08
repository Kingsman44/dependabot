# frozen_string_literal: true

require "dependabot/updater/job_json_task"

describe Dependabot::Updater::JobJsonTask do
  let(:job_path) { Rails.root.join("tmp/job-json-task-spec/job.json") }
  let(:job_payload) { { job: { "package-manager" => "bundler" } } }
  let(:context) { instance_double(Dependabot::Updater::BuilderContext::ServiceContext) }
  let(:api_client) { instance_double(Dependabot::Updater::ApiClient, record_update_job_error: nil) }

  around do |example|
    FileUtils.rm_rf(job_path.dirname)
    with_env(
      "DEPENDABOT_API_URL" => "https://dependabot.example/api/internal",
      "DEPENDABOT_JOB_ID" => "123",
      "DEPENDABOT_JOB_PATH" => job_path.to_s,
      "DEPENDABOT_JOB_TOKEN" => "secret-token"
    ) { example.run }
    FileUtils.rm_rf(job_path.dirname)
  end

  before do
    allow(Dependabot::Updater::BuilderContext).to receive(:from_env).and_return(context)
    allow(Updater::JobJsonBuilder).to receive(:call).with(context: context).and_return(job_payload)
  end

  it "writes the job json file" do
    described_class.call

    expect(JSON.parse(job_path.read)).to eq("job" => { "package-manager" => "bundler" })
  end

  it "records job json creation errors before reraising" do
    allow(Dependabot::Updater::BuilderContext).to receive(:from_env).and_raise(KeyError, "missing env")
    allow(Dependabot::Updater::ApiClient).to receive(:call).and_return(api_client)

    expect { described_class.call }.to raise_error(KeyError, "missing env")
    expect(api_client).to have_received(:record_update_job_error).with(
      error_type: "job_json_creation_failed",
      error_details: include("class" => "KeyError", "message" => "missing env")
    )
  end

  it "raises a clear Ruby error when required environment variables are missing" do
    allow(Dependabot::Updater::ApiClient).to receive(:call).and_return(api_client)

    with_env("DEPENDABOT_JOB_ID" => nil, "DEPENDABOT_JOB_TOKEN" => "") do
      expect { described_class.call }.to raise_error(
        Dependabot::Updater::JobJsonTask::MissingEnvironmentVariablesError,
        "Missing required environment variables for job json creation: DEPENDABOT_JOB_ID, DEPENDABOT_JOB_TOKEN"
      )
    end
    expect(Dependabot::Updater::ApiClient).not_to have_received(:call)
  end

  describe Dependabot::Updater::ApiClient do
    let(:client) { described_class.call }
    let(:response) { instance_double(HTTParty::Response, success?: true) }
    let(:api_url) { "https://dependabot.example/api/internal/update_jobs/123/record_update_job_error" }
    let(:api_options) do
      {
        body: JSON.generate(
          data: { "error-type" => "job_json_creation_failed", "error-details" => { "message" => "boom" } }
        ),
        headers: { "Authorization" => "Bearer secret-token", "Content-Type" => "application/json" }
      }
    end

    around do |example|
      with_env(
        "DEPENDABOT_API_URL" => "https://dependabot.example/api/internal",
        "DEPENDABOT_JOB_ID" => "123",
        "DEPENDABOT_JOB_TOKEN" => "secret-token"
      ) { example.run }
    end

    before do
      allow(described_class).to receive(:post).and_return(response)
    end

    it "posts update job errors with bearer auth" do
      client.record_update_job_error(error_type: "job_json_creation_failed", error_details: { "message" => "boom" })

      expect(described_class).to have_received(:post).with(api_url, api_options)
    end
  end
end
