# frozen_string_literal: true

require "dependabot/updater/builder_context"

RSpec.describe "dependabot:update", :standalone do # rubocop:disable RSpec/DescribeClass
  include_context "with rake helper"

  let(:task_name) { "dependabot:update" }
  let(:project_name) { "test-repo" }
  let(:package_ecosystem) { "bundler" }
  let(:directory) { "/" }
  let(:config_name) { "main" }
  let(:callback_url) { "http://127.0.0.1:12345/api/internal" }
  let(:project) { Project.new(name: project_name) }
  let(:update_job) do
    Update::Job.new(project: project, package_ecosystem: package_ecosystem, directory: directory, name: config_name)
  end
  let(:context) { instance_double(Dependabot::Updater::BuilderContext::StandaloneContext, update_job: update_job) }
  let(:callback_server) { instance_double(Updater::CallbackServer, stop: nil, url: callback_url) }
  let(:captured) { {} }
  let(:final_status) { Update::Run::SUCCESS }

  before do
    allow(Rails.env).to receive(:standalone?).and_return(true)
    allow(Dependabot::Updater::BuilderContext::StandaloneContext).to receive(:new).and_return(context)
    allow(Updater::CallbackServer).to receive(:start) do |run_store:|
      captured[:run_store] = run_store
      Updater::CallbackServer.send(:current_url!, callback_url)
      callback_server
    end
    allow(Container::Orchestrator).to receive(:call) do |run:, **_args|
      captured[:run] = run
      captured[:job_token] = run.job_token
      captured[:api_url] = AppConfig.internal_api_url
      captured[:run_store].finalize_run!(run, base_commit_sha: "abc123", status: final_status)
    end
  end

  after do
    Updater::CallbackServer.clear_current_url!
  end

  it "runs standalone updates through the local callback contract", :aggregate_failures do
    task.invoke(project_name, package_ecosystem, directory, config_name)

    expect(captured[:run_store].find(captured[:run].id)).to eq(captured[:run])
    expect(captured[:job_token]).to be_present
    expect(captured[:api_url]).to eq(callback_url)
    expect(Container::Orchestrator).to have_received(:call).with(
      run: captured[:run], project_name: project_name, package_ecosystem: package_ecosystem,
      directory: directory, config_name: config_name, command: "update_files"
    )
    expect(callback_server).to have_received(:stop)
  end

  context "when run finishes unsuccessfully" do
    let(:final_status) { Update::Run::FAILED }

    it "exits with non-zero status" do
      expect { task.invoke(project_name, package_ecosystem, directory, config_name) }
        .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }
    end
  end

  context "when container orchestration fails" do
    before do
      allow(Container::Orchestrator).to receive(:call) do |run:, **_args|
        captured[:run] = run
        raise Container::Failure, "update failed"
      end
    end

    it "marks run as system failure and exits with non-zero status", :aggregate_failures do
      expect { task.invoke(project_name, package_ecosystem, directory, config_name) }
        .to raise_error(SystemExit) { |error| expect(error.status).to eq(1) }

      expect(captured[:run]).to be_system_failure
      expect(callback_server).to have_received(:stop)
    end
  end
end
