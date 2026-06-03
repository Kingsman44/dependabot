# frozen_string_literal: true

describe "Internal update jobs", :integration, type: :request do
  include_context "with api helper"

  let(:run_store) { Updater::RunStore.instance }
  let(:update_job) { create(:update_job) }
  let(:run) { run_store.create_run!(update_job: update_job) }
  let(:token) { Updater::JobTokenIssuer.call(run_store: run_store, run: run) }
  let(:path) { "/api/internal/update_jobs/#{run.id}/record_update_job_warning" }
  let(:mutable_endpoints) do
    [
      [:post, "create_pull_request"],
      [:patch, "update_pull_request"],
      [:patch, "close_pull_request"],
      [:post, "record_update_job_error"],
      [:post, "record_update_job_unknown_error"],
      [:post, "record_update_job_warning"],
      [:post, "record_ecosystem_versions"],
      [:post, "record_ecosystem_meta"],
      [:post, "record_cooldown_meta"],
      [:post, "update_dependency_list"],
      [:post, "increment_metric"],
      [:patch, "mark_as_processed"]
    ]
  end

  after { Updater::RunStore.reset! }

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

  it "accepts valid tokens on a stub endpoint" do
    internal_api_post(path, token: token)

    expect_status(204)
  end

  it "accepts valid tokens on all mutable stub endpoints", :aggregate_failures do
    mutable_endpoints.each do |method, endpoint|
      public_send("internal_api_#{method}", "/api/internal/update_jobs/#{run.id}/#{endpoint}", token: token)

      expect_status(204)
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
end
