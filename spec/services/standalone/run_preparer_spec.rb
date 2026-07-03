# frozen_string_literal: true

describe Standalone::RunPreparer, :standalone do
  subject(:run) do
    described_class.call(
      id: run_id,
      project_name: project_name,
      package_ecosystem: "bundler",
      directory: "/",
      config_name: "default",
      dependency_names: %w[foo bar]
    )
  end

  let(:run_id) { Faker::Number.unique.number(digits: 10) }
  let(:project_name) { build(:project, namespace: "group").name }
  let(:job_token) { "standalone-token-#{run_id}" }
  let(:encrypted_token) { EncryptHelper.encrypt_deterministic(job_token) }
  let(:configuration) { build(:configuration, project_name: project_name, config_yaml: config_yaml) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: default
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

  it "creates a persisted running run", :aggregate_failures do
    prepared_run = run

    expect(Update::Run.find(run_id)).to eq(prepared_run)
    expect(prepared_run.job).to have_attributes(name: "default", package_ecosystem: "bundler", directory: "/")
    expect(prepared_run.dependency_names).to eq(%w[foo bar])
  end

  it "stores the decrypted callback token" do
    expect(run.job_token).to eq(job_token)
  end

  it "persists configuration without raw GitLab token", :aggregate_failures do
    expect(run.job.project.gitlab_access_token).to be_blank
    expect(run.job.project.configuration.updates).to include(include(package_ecosystem: "bundler"))
  end

  it "supports service context loading", :aggregate_failures do
    context = Dependabot::Job::Context::Service.new(run_id: run.id)

    expect(context.update_job).to eq(run.job)
    expect(context.config_entry).to include(name: "default", directory: "/")
  end
end
