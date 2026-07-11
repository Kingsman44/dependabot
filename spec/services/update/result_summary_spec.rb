# frozen_string_literal: true

describe Update::ResultSummary, :integration do
  subject(:summary) { described_class.call(run: run) }

  let(:run) { create(:update_run, status: Update::Run::FAILED) }
  let(:raw_details) { JSON.pretty_generate(error_message: "Updater failed", dependency_name: "rails") }
  let(:created_mr) do
    create(:merge_request, project: run.job.project, job: run.job, main_dependency: "rails",
                           update_from: "7.0.0", update_to: "7.1.0")
  end
  let(:updated_mr) do
    create(:merge_request, project: run.job.project, job: run.job, main_dependency: "rack",
                           update_from: "3.0.0", update_to: "3.1.0")
  end
  let(:expected_summary) do
    {
      status: "failed",
      merge_requests: [
        { action: "created", dependency: "rails", from: "7.0.0", to: "7.1.0" },
        { action: "updated", dependency: "rack", from: "3.0.0", to: "3.1.0" }
      ],
      warnings: [
        {
          type: "deprecated_dependency",
          title: "Deprecated dependency",
          description: "A dependency is deprecated.\nUse its replacement."
        }
      ],
      errors: [{ type: "unknown_error", details: raw_details }]
    }
  end

  before do
    run.record_pull_request!(updated_mr, action: Update::MergeRequestResult::UPDATED)
    run.record_pull_request!(created_mr, action: Update::MergeRequestResult::CREATED)
    create(:update_warning, run: run, warn_description: "A dependency is deprecated.\nUse its replacement.")
    create(
      :update_failure,
      run: run,
      klass: "unknown_error",
      message: "Updater failed",
      backtrace: "trace",
      raw_details: raw_details
    )
  end

  it "returns structured run results without presentation formatting" do
    expect(summary).to eq(expected_summary)
  end

  it "falls back to the failure message without raw details" do
    run.failures.sole.update!(raw_details: nil)

    expect(summary[:errors]).to contain_exactly(type: "unknown_error", details: "Updater failed")
  end

  it "returns stable empty collections" do
    empty_run = create(:update_run)

    expect(described_class.call(run: empty_run)).to eq(
      status: "success", merge_requests: [], warnings: [], errors: []
    )
  end
end
