# frozen_string_literal: true

describe Dependencies::UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:update_job) { project.update_jobs.first }
  let(:target_merge_request) { create(:merge_request, project: project, job: update_job) }

  before do
    clear_enqueued_jobs
    allow(Container::Orchestrator).to receive(:call) do |run:, **|
      run.update!(base_commit_sha: "test-sha", updater_finished: true)
    end
  end

  def perform_update(**args)
    job.perform_now(update_job.id, **args)
  end

  def upstream_run_attrs
    {
      name: Update::Run::VERSION_UPDATE,
      status: Update::Run::SUCCESS,
      dependency_names: [],
      dependency_group_to_refresh: nil,
      ignore_rules: false,
      security_updates_only: false
    }
  end

  def targeted_refresh_attrs
    {
      name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
      dependency_names: %w[rails rack],
      dependency_group_to_refresh: "production",
      target_merge_request_id: target_merge_request.id,
      security_updates_only: true
    }
  end

  def expect_upstream_command(update_run)
    expect(Container::Orchestrator).to have_received(:call).with(run: update_run)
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
    perform_update(**targeted_refresh_attrs)

    expect(update_job.runs.last).to have_attributes(targeted_refresh_attrs.merge(ignore_rules: false))
  end

  it "stores ignore rules flag" do
    perform_update(dependency_names: ["rails"], ignore_rules: true)

    expect(update_job.runs.last.ignore_rules).to be(true)
  end

  context "with custom result output" do
    let(:summary) { { status: "success", merge_requests: [], warnings: [], errors: [] } }

    before do
      allow(Update::ResultSummary).to receive(:call).and_return(summary)
      allow(Update::ResultTable).to receive(:call).with(summary: summary).and_return("Results:\nNo changes.")
    end

    it "builds output from the finalized run" do
      perform_update

      expect(Update::ResultSummary).to have_received(:call).with(
        run: have_attributes(status: "success", finished_at: be_present)
      )
      expect(Update::ResultTable).to have_received(:call).with(summary: summary)
      messages = update_job.runs.last.log_entries.pluck(:message)
      messages.concat(Current.update_logs.pluck(:message))
      expect(messages).to include(a_string_including("Results:"))
    end

    it "builds output for warning runs" do
      allow(Container::Orchestrator).to receive(:call) do |run:, **|
        run.record_warning!(warn_type: "deprecated", warn_title: "Deprecated", warn_description: "Replace it")
        run.update!(base_commit_sha: "test-sha", updater_finished: true)
      end

      perform_update

      expect(Update::ResultSummary).to have_received(:call).with(run: be_warning)
    end

    it "builds output for failed runs" do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")

      job.perform_now(update_job.id)

      expect(Update::ResultSummary).to have_received(:call).with(run: be_failed)
    end

    it "keeps result rendering failures nonfatal" do
      allow(Update::ResultSummary).to receive(:call).and_raise(ArgumentError, "summary failed")

      expect { perform_update }.not_to raise_error
      expect(update_job.runs.last.reload).to be_success
      expect(project.reload.last_run_status).to eq(Update::Run::SUCCESS)
    end
  end

  context "when job fails before finishing" do
    before do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")
    end

    it "marks run as failed" do
      job.perform_now(update_job.id)

      update_run = update_job.runs.last.reload
      expect(update_run).to be_failed
      expect(update_run.finished_at).to be_present
      expect(update_run.failures.pluck(:klass)).to include(
        RuntimeError.name, Dependencies::UpdateRunnerJob::UnknownUpdaterFailure.name
      )
    end
  end

  context "when the container exits without mark_as_processed" do
    before do
      allow(Container::Orchestrator).to receive(:call)
    end

    it "marks the run as failed" do
      job.perform_now(update_job.id)

      update_run = update_job.runs.order(:created_at).last
      expect(update_run).to be_failed
      expect(update_run.job_token).to be_nil
      expect(update_run.failures.last.klass).to eq(Dependencies::UpdateRunnerJob::UnknownUpdaterFailure.name)
    end
  end
end
