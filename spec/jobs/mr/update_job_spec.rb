# frozen_string_literal: true

describe Mr::UpdateJob, type: :job do
  include ActiveJob::TestHelper

  subject(:job) { described_class }

  let(:project_name) { "project" }
  let(:mr_iid) { 1 }

  before do
    allow(Update::Routers::MergeRequest::Update).to receive(:call)
  end

  it "performs enqued job" do
    perform_enqueued_jobs { job.perform_later(project_name, mr_iid) }

    expect(Update::Routers::MergeRequest::Update).to have_received(:call).with(
      project_name: project_name,
      mr_iid: mr_iid
    )
  end
end
