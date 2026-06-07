# frozen_string_literal: true

describe UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:update_job) { project.update_jobs.first }

  before do
    clear_enqueued_jobs
    allow(Container::Orchestrator).to receive(:call) do |run:, **|
      Updater::RunStore.current.finalize_run!(run, base_commit_sha: "test-sha", status: Update::Run::SUCCESS)
    end
  end

  def perform_update(**args)
    job.perform_now(update_job.id, **args)
  end

  def upstream_run_attrs
    {
      status: Update::Run::SUCCESS,
      dependency_names: [],
      dependency_group_to_refresh: nil,
      ignore_rules: false,
      security_updates_only: false
    }
  end

  def expect_upstream_command(update_run)
    expect(Container::Orchestrator).to have_received(:call).with(
      run: update_run,
      project: project,
      package_ecosystem: package_ecosystem,
      directory: update_job.directory,
      config_name: update_job.name,
      command: "update_files"
    )
  end

  it "queues job on default queue" do
    expect { job.perform_later(update_job.id) }.to have_enqueued_job(described_class)
      .with(update_job.id)
      .on_queue("default")
  end

  it "creates an upstream run and invokes the updater command", :aggregate_failures do
    perform_update(dependency_names: nil, dependency_group_to_refresh: nil, security_updates_only: false)

    update_run = update_job.runs.last
    expect(update_run).to have_attributes(upstream_run_attrs)
    expect(update_run.job_token).to be_nil
    expect_upstream_command(update_run)
  end

  it "passes targeted refresh attributes into the run", :aggregate_failures do
    perform_update(
      dependency_names: %w[rails rack],
      dependency_group_to_refresh: "production",
      security_updates_only: true
    )

    update_run = update_job.runs.last
    expect(update_run).to have_attributes(
      dependency_names: %w[rails rack],
      dependency_group_to_refresh: "production",
      ignore_rules: false,
      security_updates_only: true
    )
  end

  it "stores ignore rules flag" do
    perform_update(dependency_names: ["rails"], ignore_rules: true)

    expect(update_job.runs.last.ignore_rules).to be(true)
  end

  context "when job fails before finishing" do
    before do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")
    end

    it "marks run as system failure" do
      job.perform_now(update_job.id)

      update_run = update_job.runs.last.reload
      expect(update_run.status).to eq(Update::Run::SYSTEM_FAILURE)
      expect(update_run.finished_at).to be_present
      expect(update_run.failures.last.message).to include("premature error")
    end
  end

  context "when the container exits without mark_as_processed" do
    before do
      allow(Container::Orchestrator).to receive(:call)
    end

    it "marks the run as system_failure" do
      job.perform_now(update_job.id)

      update_run = update_job.runs.order(:created_at).last
      expect(update_run).to be_system_failure
      expect(update_run.job_token).to be_nil
      expect(update_run.failures.last.klass).to eq("container_crash")
    end
  end
end
