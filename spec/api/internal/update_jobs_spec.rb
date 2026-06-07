# frozen_string_literal: true

describe "Internal update jobs", :integration, type: :request do
  include_context "with api helper"
  include ActiveJob::TestHelper

  let(:run_store) { Updater::RunStore.instance }
  let(:update_job) { create(:update_job) }
  let(:run) { run_store.create_run!(update_job: update_job) }
  let(:token) { Updater::JobTokenIssuer.call(run_store: run_store, run: run) }
  let(:path) { "/api/internal/update_jobs/#{run.id}/create_pull_request" }
  let(:warning_path) { "/api/internal/update_jobs/#{run.id}/record_update_job_warning" }
  let(:create_payload) { JSON.parse(Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json").read) }
  let(:create_pull_request_callback_error) { nil }
  let(:mr_callback_services) do
    [Updater::Callbacks::UpdatePullRequest, Updater::Callbacks::ClosePullRequest]
  end

  before do
    clear_enqueued_jobs
    mr_callback_services.each { |service| allow(service).to receive(:call) }

    allow(Updater::Callbacks::CreatePullRequest).to receive(:call) do
      raise create_pull_request_callback_error if create_pull_request_callback_error
    end
  end

  after do
    clear_enqueued_jobs
    Updater::RunStore.reset!
  end

  it "rejects missing tokens" do
    internal_api_post(path)

    expect_status(401)
  end

  it "rejects invalid tokens" do
    internal_api_post(path, token: "wrong-token")

    expect_status(401)
  end

  it "rejects unknown jobs" do
    internal_api_post("/api/internal/update_jobs/0/record_update_job_warning", token: token)

    expect_status(404)
  end

  it "routes create pull request callbacks" do
    internal_api_post(path, token: token)

    expect_status(204)
    expect(Updater::Callbacks::CreatePullRequest).to have_received(:call)
  end

  it "routes update and close pull request callbacks", :aggregate_failures do
    internal_api_patch("/api/internal/update_jobs/#{run.id}/update_pull_request", token: token)
    expect_status(204)

    internal_api_patch("/api/internal/update_jobs/#{run.id}/close_pull_request", token: token)
    expect_status(204)

    expect(Updater::Callbacks::UpdatePullRequest).to have_received(:call)
    expect(Updater::Callbacks::ClosePullRequest).to have_received(:call)
  end

  it "routes update and close pull request post aliases", :aggregate_failures do
    internal_api_post("/api/internal/update_jobs/#{run.id}/update_pull_request", token: token)
    expect_status(204)

    internal_api_post("/api/internal/update_jobs/#{run.id}/close_pull_request", token: token)
    expect_status(204)

    expect(Updater::Callbacks::UpdatePullRequest).to have_received(:call)
    expect(Updater::Callbacks::ClosePullRequest).to have_received(:call)
  end

  context "with unsupported dependency files" do
    let(:create_pull_request_callback_error) { Gitlab::MergeRequest::DependencyFileNotSupported }

    it "returns bad request" do
      internal_api_post(path, create_payload, token: token)

      expect_status(400)
      expect(JSON.parse(response.body).dig("errors", 0, "detail")).to eq(
        "The request contains invalid or unauthorized changes"
      )
    end
  end

  context "with upstream unsupported dependency files" do
    let(:create_pull_request_callback_error) { Dependabot::DependencyFileNotSupported }

    it "returns bad request" do
      internal_api_post(path, create_payload, token: token)

      expect_status(400)
      expect(JSON.parse(response.body).dig("errors", 0, "detail")).to eq(
        "The request contains invalid or unauthorized changes"
      )
    end
  end

  context "with GitLab MR API errors" do
    let(:create_pull_request_callback_error) { Gitlab::MergeRequest::ApiError }

    it "returns server error" do
      internal_api_post(path, create_payload, token: token)

      expect_status(500)
    end
  end

  context "with unexpected callback errors" do
    let(:create_pull_request_callback_error) { StandardError.new("boom") }

    before do
      allow(ApplicationHelper).to receive(:log_error)
    end

    it "logs the error" do
      internal_api_post(path, create_payload, token: token)

      expect_status(500)
      expect(ApplicationHelper).to have_received(:log_error).with(create_pull_request_callback_error)
    end
  end

  it "rejects dependency submissions until implemented" do
    internal_api_post("/api/internal/update_jobs/#{run.id}/create_dependency_submission", token: token)

    expect_status(501)
  end

  it "normalizes kebab-case callback payload keys" do
    api = Object.new.extend(Internal::Helpers::PayloadNormalizer)
    payload = { "dependency-files" => [{ "file-name" => "Gemfile" }] }

    expect(api.deep_kebab_to_snake(payload)).to eq("dependency_files" => [{ "file_name" => "Gemfile" }])
  end

  it "returns no blocked versions" do
    internal_api_get("/api/internal/update_jobs/#{run.id}/blocked_versions", token: token)

    expect_json({ data: [] })
  end

  it "persists warning callbacks" do
    payload = {
      data: { "warn-type" => "deprecated", "warn-title" => "Deprecated", "warn-description" => "Use another" }
    }

    internal_api_post(warning_path, payload, token: token)
    expect(run.reload.warnings.first.warn_type).to eq("deprecated")
  end

  it "persists error callbacks" do
    payload = { data: { "error-type" => "git_dependency_file_not_found", "error-details" => { message: "missing" } } }

    internal_api_post("/api/internal/update_jobs/#{run.id}/record_update_job_error", payload, token: token)
    expect(run.reload.failures.first.klass).to eq("git_dependency_file_not_found")
  end

  it "persists unknown error callbacks" do
    payload = { data: { "error-details" => { message: "unknown" } } }

    internal_api_post("/api/internal/update_jobs/#{run.id}/record_update_job_unknown_error", payload, token: token)
    expect(run.reload.failures.first.klass).to eq("unknown_error")
  end

  it "persists metadata callbacks" do
    payload = { data: { "package-manager" => "bundler" } }

    internal_api_post("/api/internal/update_jobs/#{run.id}/record_ecosystem_versions", payload, token: token)
    expect(run.reload.ecosystem_versions).to eq("package_manager" => "bundler")
  end

  it "persists dependency list callbacks" do
    payload = { data: { dependencies: [{ name: "rails" }], "dependency-files" => ["Gemfile"] } }

    internal_api_post("/api/internal/update_jobs/#{run.id}/update_dependency_list", payload, token: token)
    expect(run.job.reload.dependency_files).to eq(["Gemfile"])
  end

  it "marks runs as processed" do
    request = -> { mark_run_as_processed }

    expect(&request).to have_enqueued_job(PostUpdateHooksJob).with(run.id)
    expect(run.reload).to be_success
  end

  def mark_run_as_processed
    internal_api_patch(
      "/api/internal/update_jobs/#{run.id}/mark_as_processed",
      { data: { "base-commit-sha" => "abc123" } },
      token: token
    )
  end

  it "increments metric callbacks" do
    counter = Class.new { def increment(_tags); end }.new
    allow(counter).to receive(:increment)
    allow(Yabeda).to receive(:public_send).with("updater_callback").and_return(counter)

    internal_api_post(
      "/api/internal/update_jobs/#{run.id}/increment_metric",
      { data: { metric: "updater_callback" } },
      token: token
    )
    expect_status(204)
  end
end
