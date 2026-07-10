# frozen_string_literal: true

describe Update::ResultTable do
  subject(:result_table) { described_class.call(summary: summary) }

  let(:summary) do
    {
      status: "failed",
      merge_requests: [{ action: "created", dependency: "rails", from: "7.0.0", to: "7.1.0" }],
      warnings: [{ type: "deprecated", title: "Deprecated", description: "Use another dependency" }],
      errors: [{ type: "unknown_error", message: "Updater failed" }]
    }
  end

  it "renders each nonempty result section" do
    expect(result_table).to include(
      "Results:", "Changes to Dependabot Merge Requests", "created", "Warnings", "Errors"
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
    summary = { status: "success", merge_requests: [], warnings: [], errors: [] }

    expect(described_class.call(summary: summary)).to eq("Results:\nNo changes, warnings, or errors.")
  end

  it "normalizes and truncates display cells" do
    long_text = "x" * 150
    expected_text = "x" * 111
    summary[:errors] = [{ type: "unknown_error", message: "first\n#{long_text}" }]

    expect(result_table).to include("first #{expected_text}...")
    expect(result_table).not_to include("first\n")
  end
end
