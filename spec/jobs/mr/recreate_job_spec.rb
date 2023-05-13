# frozen_string_literal: true

describe Mr::RecreateJob, type: :job do
  include ActiveJob::TestHelper

  subject(:job) { described_class }

  let(:project_name) { "project" }
  let(:mr_iid) { 1 }
  let(:discussion_id) { 123 }

  before do
    allow(Update::Routers::MergeRequest::Recreate).to receive(:call)
  end

  it "performs enqued job" do
    perform_enqueued_jobs { job.perform_later(project_name, mr_iid, discussion_id) }

    expect(Update::Routers::MergeRequest::Recreate).to have_received(:call).with(
      project_name: project_name,
      mr_iid: mr_iid,
      discussion_id: discussion_id
    )
  end
end
