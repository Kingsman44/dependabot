# frozen_string_literal: true

describe Update::ResultTable do
  subject(:result_table) { described_class.call(run) }

  let(:run) { instance_double(Update::Run) }
  let(:summary) do
    {
      status: "failed",
      merge_requests: [{ action: "created", dependency: "rails", from: "7.0.0", to: "7.1.0" }],
      warnings: [{ type: "deprecated", title: "Deprecated", description: "Use another dependency" }],
      errors: [{ type: "unknown_error", details: "Updater failed" }]
    }
  end

  before do
    allow(Update::ResultSummary).to receive(:call).with(run: run).and_return(summary)
  end

  it "renders each nonempty result section" do
    expect(result_table).to include(
      "Results:", "Changes to Dependabot Merge Requests", "created", "Warnings", "Errors", "Details"
    )
    expect(result_table).to include("rails ( from 7.0.0 to 7.1.0 )", "Updater failed")
  end

  it "omits empty result sections" do
    summary[:merge_requests] = []
    summary[:warnings] = []

    expect(result_table).to include("Errors")
    expect(result_table).not_to include("Changes to Dependabot Merge Requests", "Warnings")
  end

  it "renders an explicit no-op result" do
    summary.replace(status: "success", merge_requests: [], warnings: [], errors: [])

    expect(described_class.call(run)).to eq("Results: No changes, warnings, or errors.")
  end

  context "with expanded error details" do
    let(:summary) do
      {
        status: "failed",
        merge_requests: [],
        warnings: [],
        errors: [{
          type: "unknown_error",
          details: JSON.pretty_generate({
            dependencies: [{ name: "rails", version: "7.0.0" }],
            explanation: { conflicting: true }
          })
        }]
      }
    end

    let(:expected_results) do
      <<~TEXT
        Results:
        +------------------------------------------+
        |                  Errors                  |
        +---------------+--------------------------+
        | Type          | Details                  |
        +---------------+--------------------------+
        | unknown_error | {                        |
        |               |   "dependencies": [      |
        |               |     {                    |
        |               |       "name": "rails",   |
        |               |       "version": "7.0.0" |
        |               |     }                    |
        |               |   ],                     |
        |               |   "explanation": {       |
        |               |     "conflicting": true  |
        |               |   }                      |
        |               | }                        |
        +---------------+--------------------------+
      TEXT
    end

    it "includes expanded error details" do
      expect(result_table).to eq(expected_results.strip)
    end
  end
end
