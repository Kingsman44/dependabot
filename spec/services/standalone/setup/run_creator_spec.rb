# frozen_string_literal: true

describe Standalone::Setup::RunCreator, :standalone do
  subject(:create_run) do
    described_class.call(project_name: project.name, security_updates_only: security_updates_only)
  end

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:run_id) { Faker::Number.unique.number(digits: 9) }
  let(:job_token) { "standalone-token-#{run_id}" }
  let(:security_updates_only) { false }
  let(:configured_dependency_names) { nil }
  let(:target_dependency_names) { %w[rails rack] }
  let(:env) do
    {
      "DEPENDABOT_JOB_ID" => run_id.to_s,
      "DEPENDABOT_JOB_TOKEN" => job_token,
      "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => nil
    }
  end

  around do |example|
    with_env(env) { example.run }
  end

  before do
    allow(StandaloneConfig).to receive(:dependency_names).and_return(configured_dependency_names)
    allow(Update::TargetDependencies).to receive(:call).with(update_job).and_return(target_dependency_names)
  end

  it "creates a persisted version run addressable by its external ID", :aggregate_failures do
    run = create_run

    expect(run).to have_attributes(
      id: run_id, job: update_job, name: Update::Run::VERSION_UPDATE,
      status: Update::Run::RUNNING, security_updates_only: false, ignore_rules: false
    )
    expect(run.job_token).to eq(job_token)
    expect(run.dependency_names).to be_empty
    expect(Dependabot::Job::Context.new(run_id: run_id).update_job).to eq(update_job)
  end

  context "with security updates only" do
    let(:security_updates_only) { true }

    it "targets vulnerable dependencies" do
      run = create_run

      expect(run).to have_attributes(name: Update::Run::SECURITY_UPDATE, security_updates_only: true)
      expect(run.dependency_names).to eq(target_dependency_names)
      expect(Update::TargetDependencies).to have_received(:call).with(update_job)
    end
  end

  context "with explicit dependency names" do
    let(:security_updates_only) { true }
    let(:configured_dependency_names) { "rails,rack" }

    it "uses configured names without calculating targets" do
      expect(create_run.dependency_names).to eq(%w[rails rack])
      expect(Update::TargetDependencies).not_to have_received(:call)
    end
  end

  context "without a plain job token" do
    let(:encrypted_token) { EncryptHelper.encrypt_deterministic(job_token) }
    let(:env) do
      {
        "DEPENDABOT_JOB_ID" => run_id.to_s,
        "DEPENDABOT_JOB_TOKEN" => nil,
        "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => encrypted_token
      }
    end

    it "decrypts the callback token" do
      expect(create_run.job_token).to eq(job_token)
    end
  end
end
