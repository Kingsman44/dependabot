# frozen_string_literal: true

describe "Internal update jobs", :integration, type: :request do
  include_context "with api helper"
  include ActiveJob::TestHelper

  let(:update_job) { create(:update_job) }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:token) { run.job_token }
  let(:path) { endpoint_path("create_pull_request") }
  let(:warning_path) { endpoint_path("record_update_job_warning") }
  let(:create_payload) { callback_fixture("create_pull_request") }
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
  end

  it "rejects missing tokens" do
    internal_api_post(path)

    expect_status(401)
  end

  it "rejects invalid tokens" do
    internal_api_post(path, token: "invalid")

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
    internal_api_patch(endpoint_path("update_pull_request"), token: token)
    expect_status(204)

    internal_api_patch(endpoint_path("close_pull_request"), token: token)
    expect_status(204)

    expect(Updater::Callbacks::UpdatePullRequest).to have_received(:call)
    expect(Updater::Callbacks::ClosePullRequest).to have_received(:call)
  end

  it "routes update and close pull request post aliases", :aggregate_failures do
    internal_api_post(endpoint_path("update_pull_request"), token: token)
    expect_status(204)

    internal_api_post(endpoint_path("close_pull_request"), token: token)
    expect_status(204)

    expect(Updater::Callbacks::UpdatePullRequest).to have_received(:call)
    expect(Updater::Callbacks::ClosePullRequest).to have_received(:call)
  end

  describe "callback request schemas" do
    callback_requests = {
      "close_pull_request" => "close_pull_request",
      "create_pull_request" => "create_pull_request",
      "grouped_close_pull_request" => "close_pull_request",
      "grouped_create_pull_request" => "create_pull_request",
      "grouped_dependencies_changed_close_pull_request" => "close_pull_request",
      "grouped_dependencies_removed_close_pull_request" => "close_pull_request",
      "grouped_update_pull_request" => "update_pull_request",
      "nuget_grouped_update_pull_request" => "update_pull_request",
      "update_pull_request" => "update_pull_request"
    }

    callback_requests.each do |fixture_name, endpoint|
      it "accepts schema-valid #{fixture_name} requests" do
        payload = callback_fixture(fixture_name)

        schema_validated_post(endpoint, payload)
        expect_status(204)
      end
    end
  end

  context "with unsupported dependency files" do
    let(:create_pull_request_callback_error) { Gitlab::MergeRequest::DependencyFileNotSupported }

    it "returns bad request" do
      schema_validated_post("create_pull_request", create_payload)

      expect_status(400)
      expect(JSON.parse(response.body).dig("errors", 0, "detail")).to eq(
        "The request contains invalid or unauthorized changes"
      )
    end
  end

  context "with upstream unsupported dependency files" do
    let(:create_pull_request_callback_error) { Dependabot::DependencyFileNotSupported }

    it "returns bad request" do
      schema_validated_post("create_pull_request", create_payload)

      expect_status(400)
      expect(JSON.parse(response.body).dig("errors", 0, "detail")).to eq(
        "The request contains invalid or unauthorized changes"
      )
    end
  end

  context "with GitLab MR API errors" do
    let(:create_pull_request_callback_error) { Gitlab::MergeRequest::ApiError }

    it "returns server error" do
      schema_validated_post("create_pull_request", create_payload)

      expect_status(500)
    end
  end

  context "with unexpected callback errors" do
    let(:create_pull_request_callback_error) { StandardError.new("boom") }

    before do
      allow(ApplicationHelper).to receive(:log_error)
    end

    it "logs the error" do
      schema_validated_post("create_pull_request", create_payload)

      expect_status(500)
      expect(ApplicationHelper).to have_received(:log_error).with(create_pull_request_callback_error)
    end
  end

  it "rejects dependency submissions until implemented" do
    internal_api_post(endpoint_path("create_dependency_submission"), token: token)

    expect_status(501)
  end

  it "normalizes kebab-case callback payload keys" do
    api = Object.new.extend(Internal::Helpers::PayloadNormalizer)
    payload = { "dependency-files" => [{ "file-name" => "Gemfile" }] }

    expect(api.deep_kebab_to_snake(payload)).to eq("dependency_files" => [{ "file_name" => "Gemfile" }])
  end

  it "returns no blocked versions" do
    internal_api_get(endpoint_path("blocked_versions"), token: token)

    expect_json({ data: [] })
  end

  it "returns update job errors" do
    create(:update_failure, run: run, klass: "unknown_error", message: "boom", backtrace: "line 1")
    create(:update_failure, run: run, klass: "api_error", message: "bad", backtrace: "line 2")

    internal_api_get(endpoint_path("update_job_errors"), token: token)

    expected_errors = [
      { klass: "unknown_error", message: "boom", backtrace: "line 1" },
      { klass: "api_error", message: "bad", backtrace: "line 2" }
    ]

    expect_status(200)
    expect_json(expected_errors)
  end

  it "persists warning callbacks" do
    payload = {
      "data" => { "warn-type" => "deprecated", "warn-title" => "Deprecated", "warn-description" => "Use another" }
    }

    schema_validated_post("record_update_job_warning", payload)
    expect(run.reload.warnings.first.warn_type).to eq("deprecated")
  end

  it "persists error callbacks" do
    payload = {
      "data" => { "error-type" => "git_dependency_file_not_found", "error-details" => { "message" => "missing" } }
    }

    schema_validated_post("record_update_job_error", payload)
    expect(run.reload.failures.first.klass).to eq("git_dependency_file_not_found")
  end

  it "persists unknown error callbacks" do
    payload = { "data" => { "error-type" => "unknown_error", "error-details" => { "message" => "unknown" } } }

    schema_validated_post("record_update_job_unknown_error", payload)
    expect(run.reload.failures.first.klass).to eq("unknown_error")
  end

  it "persists metadata callbacks" do
    payload = { "data" => { "ecosystem_versions" => { "package-manager" => "bundler" } } }

    schema_validated_post("record_ecosystem_versions", payload)
    expect(run.reload.ecosystem_versions).to eq("package_manager" => "bundler")
  end

  it "persists dependency list callbacks" do
    payload = { "data" => { "dependencies" => [{ "name" => "rails" }], "dependency_files" => ["Gemfile"] } }

    schema_validated_post("update_dependency_list", payload)
    expect(run.job.reload.dependencies).to eq([{ "name" => "rails" }])
    expect(run.job.dependency_files).to eq(["Gemfile"])
  end

  it "marks runs as processed" do
    mark_run_as_processed

    expect(run.reload).to be_updater_finished
    expect(run).to be_running
  end

  it "increments metric callbacks" do
    counter = Class.new { def increment(_tags); end }.new
    allow(counter).to receive(:increment)
    allow(Yabeda).to receive(:metrics).and_return("updater_callback" => counter)

    schema_validated_post("increment_metric", { "data" => { "metric" => "updater_callback", "tags" => {} } })
    expect_status(204)
  end

  def endpoint_path(endpoint)
    "/api/internal/update_jobs/#{run.id}/#{endpoint}"
  end

  def callback_fixture(name)
    JSON.parse(Rails.root.join("spec/fixtures/updater/callbacks/#{name}.json").read)
  end

  def schema_validated_post(endpoint, payload)
    expect_schema_valid(endpoint, payload)
    internal_api_post(endpoint_path(endpoint), payload, token: token)
  end

  def schema_validated_patch(endpoint, payload)
    expect_schema_valid(endpoint, payload)
    internal_api_patch(endpoint_path(endpoint), payload, token: token)
  end

  def expect_schema_valid(endpoint, payload)
    schemer = JSONSchemer.schema(Schemas.internal_api_payload_schema(endpoint))
    result = Schemas::ValidationResult.new(schemer.validate(payload))

    expect(result).to be_success, "#{endpoint}: #{result.error_message}"
  end

  def mark_run_as_processed
    schema_validated_patch("mark_as_processed", { "data" => { "base-commit-sha" => "abc123" } })
  end
end
