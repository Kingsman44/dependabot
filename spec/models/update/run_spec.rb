# frozen_string_literal: true

describe Update::Run, :integration do
  let(:update_run) { create(:update_run) }
  let(:merge_request) { create(:merge_request, project: update_run.job.project) }

  describe "associations" do
    let(:warning) { create(:update_warning, run: update_run) }

    it "records merge requests with their result action" do
      result = update_run.record_pull_request!(merge_request, action: "created")

      expect(result).to be_created
      expect(update_run.merge_requests.reload).to contain_exactly(merge_request)
    end

    it "records the same merge request idempotently" do
      2.times { update_run.record_pull_request!(merge_request, action: "updated") }

      expect(update_run.merge_request_results.count).to eq(1)
      expect(update_run.merge_request_results.sole).to be_updated
    end

    it "owns warning rows" do
      expect(update_run.warnings).to contain_exactly(warning)
    end
  end

  describe "upstream callback persistence" do
    subject(:run) { create(:update_run, :running) }

    it "supports upstream callback persistence fields", :aggregate_failures do
      expect(run).to be_running
      expect(run.job_token).to be_present
      expect(run.dependency_names).to eq([])
      expect(run.dependency_group_to_refresh).to be_nil
      expect(run.name).to eq(Update::Run::VERSION_UPDATE)
      expect(run).not_to be_updating_pull_request
      expect(run.ignore_rules).to be(false)
      expect(run.security_updates_only).to be(false)
      expect(run.merge_request_budget).to eq(-1)
      expect(run.ecosystem_versions).to eq({})
      expect(run.ecosystem_meta).to eq({})
      expect(run.cooldown_meta).to eq({})
    end

    it "detects failed runs" do
      run.failed!

      expect(run).to be_failed
    end

    it "detects merge request update runs from name" do
      run.name = Update::Run::MERGE_REQUEST_UPDATE

      expect(run).to be_updating_pull_request
    end
  end

  describe "callback mutation methods" do
    subject(:run) { create(:update_run, :running) }

    before { record_callback_data }

    it "records failures and warnings", :aggregate_failures do
      failure = run.reload.failures.first

      expect(failure).to have_attributes(
        error_type: "git_dependency_file_not_found",
        klass: Update::Failure::UNKNOWN_ERROR_KLASS,
        message: "missing",
        raw_details: JSON.pretty_generate(message: "missing")
      )
      expect(run.warnings.first.warn_type).to eq("deprecated")
    end

    it "records metadata", :aggregate_failures do
      expect(run.reload.ecosystem_versions).to include("package-manager" => "bundler")
      expect(run.ecosystem_meta).to include("manager" => "bundler")
      expect(run.cooldown_meta).to include("dependencies" => [])
    end

    it "records merge requests" do
      expect(run.reload.merge_requests).to include(merge_request)
    end

    it "finalizes and rejects the previous callback token", :aggregate_failures do
      token = run.job_token
      run.finalize!

      expect(run.reload).to be_failed
      expect(run.job_token).to be_nil
      expect(run.verify_token(token)).to be(false)
    end

    it "records standard error failures", :aggregate_failures do
      run.record_failure!("container_failure", error_details: Container::Failure.new("updater crashed"))
      failure = run.reload.failures.last

      expect(run).to be_running
      expect(failure).to have_attributes(
        error_type: "container_failure",
        klass: Container::Failure.name,
        message: "updater crashed",
        backtrace: "",
        raw_details: nil
      )
    end
  end

  def record_callback_data
    run.record_failure!(
      "git_dependency_file_not_found",
      error_details: { klass: Update::Failure::UNKNOWN_ERROR_KLASS, message: "missing", backtrace: "" },
      raw_details: JSON.pretty_generate(message: "missing")
    )
    run.record_warning!(warn_type: "deprecated", warn_title: "Deprecated", warn_description: "Use another")
    run.record_ecosystem_versions!({ "package-manager" => "bundler" })
    run.record_ecosystem_meta!({ "manager" => "bundler" })
    run.record_cooldown_meta!({ "dependencies" => [] })
    run.record_pull_request!(merge_request, action: "created")
  end
end
