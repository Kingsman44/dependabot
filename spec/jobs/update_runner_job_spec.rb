# frozen_string_literal: true

describe UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:update_job) { project.update_jobs.first }

  before do
    clear_enqueued_jobs
    allow(Container::Orchestrator).to receive(:call)
  end

  def perform_update(**args)
    job.perform_now(update_job.id, **args)
  end

  def upstream_run_attrs
    {
      status: Update::Run::RUNNING,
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

  def create_grouped_mr(group_name, dependency_names)
    create(
      :merge_request,
      job: update_job,
      project: project,
      dependency_group_name: group_name,
      dependency_changes: dependency_names.map { |name| { "name" => name } }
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
    expect(update_run.job_token).to be_present
    expect_upstream_command(update_run)
    expect(GroupedRefreshSchedulerJob).not_to have_been_enqueued
  end

  it "enqueues grouped refresh scheduler with pre-update snapshot" do
    create_grouped_mr("production", %w[rails rack])
    allow(Container::Orchestrator).to receive(:call) { create_grouped_mr("new-group", ["new-dep"]) }

    perform_update(dependency_names: nil, dependency_group_to_refresh: nil, security_updates_only: false)

    expect(GroupedRefreshSchedulerJob).to have_been_enqueued.with(
      update_job.id,
      refreshes: [{ "dependency_group_name" => "production", "dependency_names" => %w[rails rack] }]
    )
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
    expect(GroupedRefreshSchedulerJob).not_to have_been_enqueued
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
end
