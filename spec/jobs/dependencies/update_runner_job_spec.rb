# frozen_string_literal: true

describe Dependencies::UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:update_job) { project.update_jobs.first }
  let(:target_merge_request) { create(:merge_request, project: project, job: update_job, iid: 999) }
  let(:unrelated_merge_request) { create(:merge_request, project: project, job: nil, iid: 1000) }
  let(:discussion_replier) { Gitlab::MergeRequest::DiscussionReplier }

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
    before do
      allow(Update::ResultTable).to receive(:call).and_return(merge_request: "No changes.")
    end

    it "builds output from the finalized run" do
      perform_update

      expect(Update::ResultTable).to have_received(:call).with(
        have_attributes(status: "success", finished_at: be_present)
      )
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

      expect(Update::ResultTable).to have_received(:call).with(be_warning)
    end

    it "builds output for failed runs" do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")

      job.perform_now(update_job.id)

      expect(Update::ResultTable).to have_received(:call).with(be_failed)
    end

    it "keeps result rendering failures nonfatal" do
      allow(Update::ResultTable).to receive(:call).and_raise(ArgumentError, "table failed")

      expect { perform_update }.not_to raise_error
      expect(update_job.runs.last.reload).to be_success
      expect(project.reload.last_run_status).to eq(Update::Run::SUCCESS)
    end
  end

  context "when triggered from a merge request discussion" do
    let(:discussion_id) { "discussion-123" }
    let(:merge_request_results) { "Changes to Dependabot Merge Requests" }
    let(:warning_results) { "Warnings: deprecated dependency" }
    let(:error_results) { "Errors: updater failed" }

    before do
      allow(Update::ResultTable).to receive(:call).and_return(
        merge_request: merge_request_results,
        error: error_results
      )
      allow(discussion_replier).to receive(:call)
    end

    def perform_discussion_update(**args)
      perform_update(**targeted_refresh_attrs, **args, discussion_id: discussion_id)
    end

    def perform_final_discussion_update
      runner = job.new(update_job.id, **targeted_refresh_attrs, discussion_id: discussion_id)
      retry_exceptions = [StandardError, described_class::UpdateRunFailure]
      runner.executions = UpdaterConfig.job_retries
      runner.exception_executions = { retry_exceptions.to_s => UpdaterConfig.job_retries }
      runner.perform_now
    end

    def expect_discussion_reply(note:, resolve_discussion:)
      expect(discussion_replier).to have_received(:call).with(
        project_name: project.name,
        mr_iid: target_merge_request.iid,
        discussion_id: discussion_id,
        note: note,
        resolve_discussion: resolve_discussion
      )
    end

    def finish_with_warning(run)
      run.record_warning!(warn_type: "deprecated", warn_title: "Deprecated", warn_description: "Replace it")
      run.update!(base_commit_sha: "test-sha", updater_finished: true)
    end

    it "reports success and resolves discussion" do
      perform_discussion_update

      expect_discussion_reply(
        note: "Update run finished successfully!\n\n```\n#{merge_request_results}\n```",
        resolve_discussion: true
      )
    end

    it "reports a successful run without merge request changes" do
      allow(Update::ResultTable).to receive(:call).and_return({})

      perform_discussion_update

      expect_discussion_reply(
        note: "Update run finished successfully!\n\n```\n#{Update::ResultTable::NO_RESULTS}\n```",
        resolve_discussion: true
      )
    end

    it "reports warning results and resolves discussion" do
      allow(Update::ResultTable).to receive(:call).and_return(warning: warning_results)
      allow(Container::Orchestrator).to receive(:call) { |run:, **| finish_with_warning(run) }

      perform_discussion_update

      expect_discussion_reply(
        note: ":warning: Update run finished with warnings! :warning:\n\n```\n#{warning_results}\n```",
        resolve_discussion: true
      )
    end

    it "includes merge request changes in warning results" do
      allow(Update::ResultTable).to receive(:call).and_return(
        merge_request: merge_request_results,
        warning: warning_results
      )
      allow(Container::Orchestrator).to receive(:call) { |run:, **| finish_with_warning(run) }

      perform_discussion_update

      expect_discussion_reply(
        note: ":warning: Update run finished with warnings! :warning:\n\n```\n" \
              "#{merge_request_results}\n\n#{warning_results}\n```",
        resolve_discussion: true
      )
    end

    it "waits until the final attempt before reporting failure" do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")

      perform_discussion_update

      expect(discussion_replier).not_to have_received(:call)
    end

    it "reports failure without resolving discussion after the final attempt", :aggregate_failures do
      allow(Container::Orchestrator).to receive(:call).and_raise("premature error")

      expect { perform_final_discussion_update }.to raise_error(described_class::UpdateRunFailure)
      expect_discussion_reply(
        note: ":x: Update run failed! :x:\n\n```\n#{error_results}\n```",
        resolve_discussion: false
      )
    end

    it "does not reply when discussion id is missing" do
      perform_update(**targeted_refresh_attrs)

      expect(discussion_replier).not_to have_received(:call)
    end

    it "does not reply for a merge request outside the update job" do
      perform_discussion_update(target_merge_request_id: unrelated_merge_request.id)

      expect(discussion_replier).not_to have_received(:call)
    end

    it "keeps discussion reply failures nonfatal" do
      allow(discussion_replier).to receive(:call).and_raise("reply failed")

      expect { perform_discussion_update }.not_to raise_error
      expect(update_job.runs.last.reload).to be_success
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
      expect(update_run.failures.pluck(:error_type)).to all(eq(Update::Failure::UNKNOWN_FAILURE_TYPE))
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
      expect(update_run.failures.last).to have_attributes(
        error_type: Update::Failure::UNKNOWN_FAILURE_TYPE,
        klass: Dependencies::UpdateRunnerJob::UnknownUpdaterFailure.name
      )
    end
  end
end
