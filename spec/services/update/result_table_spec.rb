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

  it "returns each nonempty result section" do
    results = result_table.transform_values(&:to_s)

    expect(results).to match(
      merge_request: a_string_including("Changes to Dependabot Merge Requests", "created", "rails"),
      warning: a_string_including("Warnings", "Deprecated"),
      error: a_string_including("Errors", "Updater failed")
    )
  end

  it "omits empty result sections" do
    summary[:merge_requests] = []
    summary[:warnings] = []

    expect(result_table.transform_values(&:to_s)).to match(error: a_string_including("Errors"))
  end

  it "returns an empty result" do
    summary.replace(status: "success", merge_requests: [], warnings: [], errors: [])

    expect(described_class.call(run)).to eq({})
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
      expect(result_table.fetch(:error).to_s).to eq(expected_results.strip)
    end
  end
end
