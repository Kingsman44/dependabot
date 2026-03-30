# frozen_string_literal: true

describe State::GlobalSyncJob, :integration, type: :job do
  subject(:job) { described_class }

  let!(:first_project) { create(:project) }
  let!(:second_project) { create(:project) }

  let(:config_sync_set) { instance_double(ActiveJob::ConfiguredJob, perform_later: nil) }

  before do
    allow(GoodJob::Batch).to receive(:enqueue).and_yield
    allow(State::ProjectConfigurationSyncJob).to receive(:set).with(queue: :low).and_return(config_sync_set)
  end

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "creates a batch with project sync callback" do
    job.perform_now

    expect(GoodJob::Batch).to have_received(:enqueue).with(on_finish: State::ProjectSyncCallbackJob)
  end

  it "enqueues configuration sync for each project" do
    job.perform_now

    expect(config_sync_set).to have_received(:perform_later).with(first_project.id)
    expect(config_sync_set).to have_received(:perform_later).with(second_project.id)
  end
end
