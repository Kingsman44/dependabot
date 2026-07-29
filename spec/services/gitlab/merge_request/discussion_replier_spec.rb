# frozen_string_literal: true

describe Gitlab::MergeRequest::DiscussionReplier do
  subject(:reply) do
    described_class.call(
      project_name: project_name,
      mr_iid: mr_iid,
      discussion_id: discussion_id,
      note: note,
      resolve_discussion: resolve_discussion
    )
  end

  let(:gitlab) do
    instance_double(
      Gitlab::Client,
      create_merge_request_discussion_note: nil,
      resolve_merge_request_discussion: nil
    )
  end
  let(:project_name) { "test" }
  let(:mr_iid) { 1 }
  let(:discussion_id) { "112r" }
  let(:note) { "test" }
  let(:resolve_discussion) { false }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
  end

  it "adds reply to merge request note without resolving discussion", :aggregate_failures do
    reply

    expect(gitlab).to have_received(:create_merge_request_discussion_note).with(
      project_name,
      mr_iid,
      discussion_id,
      body: note
    )
    expect(gitlab).not_to have_received(:resolve_merge_request_discussion)
  end

  context "when discussion should be resolved" do
    let(:resolve_discussion) { true }

    it "resolves discussion after replying", :aggregate_failures do
      reply

      expect(gitlab).to have_received(:create_merge_request_discussion_note)
      expect(gitlab).to have_received(:resolve_merge_request_discussion).with(
        project_name,
        mr_iid,
        discussion_id,
        resolved: true
      )
    end
  end
end
