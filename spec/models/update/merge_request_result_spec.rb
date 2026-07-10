# frozen_string_literal: true

describe Update::MergeRequestResult, :integration do
  let(:run) { create(:update_run) }
  let(:merge_request) { create(:merge_request, project: run.job.project, job: run.job) }

  it "defaults action to unknown" do
    result = described_class.create!(run: run, merge_request: merge_request)

    expect(result).to be_unknown
  end

  it "rejects unsupported actions" do
    result = described_class.new(run: run, merge_request: merge_request, action: "closed")

    expect(result).not_to be_valid
    expect(result.errors[:action]).to include("is not included in the list")
  end

  it "persists action in standalone mode", :standalone do
    result = described_class.create!(run: run, merge_request: merge_request, action: "created")

    expect(result.reload).to be_created
  end

  it "keeps one result per run and merge request" do
    described_class.create!(run: run, merge_request: merge_request)

    expect { described_class.create!(run: run, merge_request: merge_request) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end
end
