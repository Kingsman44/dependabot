# frozen_string_literal: true

describe "Internal update jobs standalone", :standalone, type: :request do
  include_context "with api helper"

  let(:run) do
    Standalone::RunPreparer.call(
      id: 123,
      project_name: project_name,
      package_ecosystem: "bundler",
      directory: "/",
      config_name: "main"
    )
  end
  let(:project_name) { "group/project" }
  let(:token) { "standalone-token" }
  let(:encrypted_token) { EncryptHelper.encrypt_deterministic(token) }
  let(:configuration) { build(:configuration, project_name: project_name, config_yaml: config_yaml) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: main
          schedule:
            interval: weekly
    YAML
  end

  around do |example|
    with_env("ENCRYPTED_DEPENDABOT_JOB_TOKEN" => encrypted_token) { example.run }
  end

  before do
    allow(Dependabot::Config::Fetcher).to receive(:call).with(project_name).and_return(configuration)
  end

  it "persists warning callbacks through SQLite" do
    payload = {
      "data" => { "warn-type" => "deprecated", "warn-title" => "Deprecated", "warn-description" => "Use another" }
    }

    internal_api_post(endpoint_path("record_update_job_warning"), payload, token: token)

    expect_status(204)
    expect(run.reload.warnings.first.warn_type).to eq("deprecated")
  end

  it "persists dependency list callbacks through SQLite", :aggregate_failures do
    payload = { "data" => { "dependencies" => [{ "name" => "rails" }], "dependency_files" => ["Gemfile"] } }

    internal_api_post(endpoint_path("update_dependency_list"), payload, token: token)

    expect_status(204)
    expect(run.job.reload.dependencies).to eq([{ "name" => "rails" }])
    expect(run.job.dependency_files).to eq(["Gemfile"])
  end

  def endpoint_path(endpoint)
    "/api/internal/update_jobs/#{run.id}/#{endpoint}"
  end
end
