# frozen_string_literal: true

describe State::ProjectSyncCallbackJob, :integration, type: :job do
  subject(:job) { described_class }

  let!(:first_project) { create(:project) }
  let!(:second_project) { create(:project) }

  let(:mr_sync_set) { instance_double(ActiveJob::ConfiguredJob, perform_later: nil) }

  before do
    allow(GoodJob::Batch).to receive(:enqueue).and_yield
    allow(State::MergeRequestSyncJob).to receive(:set).with(queue: :low).and_return(mr_sync_set)
  end

  it "queues job in low queue" do
    expect { job.perform_later(nil, nil) }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "enqueues merge request sync for each project" do
    job.perform_now(nil, nil)

    expect(mr_sync_set).to have_received(:perform_later).with(first_project.id)
    expect(mr_sync_set).to have_received(:perform_later).with(second_project.id)
  end
end
