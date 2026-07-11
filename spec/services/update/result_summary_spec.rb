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
      errors: [{ type: Update::Failure::UNKNOWN_FAILURE_TYPE, details: raw_details }]
    }
  end

  before do
    run.record_pull_request!(updated_mr, action: Update::MergeRequestResult::UPDATED)
    run.record_pull_request!(created_mr, action: Update::MergeRequestResult::CREATED)
    create(:update_warning, run: run, warn_description: "A dependency is deprecated.\nUse its replacement.")
    create(
      :update_failure,
      run: run,
      error_type: Update::Failure::UNKNOWN_FAILURE_TYPE,
      klass: Update::Failure::UNKNOWN_ERROR_KLASS,
      message: "Updater failed",
      backtrace: "trace",
      raw_details: raw_details
    )
  end

  it "returns structured run results without presentation formatting" do
    expect(summary).to eq(expected_summary)
  end

  it "returns structured error details when raw details are unavailable" do
    run.failures.sole.update!(raw_details: nil)
    details = JSON.pretty_generate(error_class: Update::Failure::UNKNOWN_ERROR_KLASS, error_message: "Updater failed")

    expect(summary[:errors]).to contain_exactly(type: Update::Failure::UNKNOWN_FAILURE_TYPE, details: details)
  end

  it "returns stable empty collections" do
    empty_run = create(:update_run)

    expect(described_class.call(run: empty_run)).to eq(
      status: "success", merge_requests: [], warnings: [], errors: []
    )
  end
end
