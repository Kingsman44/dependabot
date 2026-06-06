# frozen_string_literal: true

describe GroupedRefreshSchedulerJob, type: :job do
  subject(:job) { described_class }

  let(:update_job) { create(:update_job) }
  let(:refreshes) do
    [{ "dependency_group_name" => "production", "dependency_names" => %w[rails rack] }]
  end

  before do
    allow(Updater::GroupedRefreshScheduler).to receive(:call)
  end

  it "queues job on default queue" do
    expect { job.perform_later(update_job.id, refreshes: refreshes) }.to have_enqueued_job(described_class)
      .with(update_job.id, refreshes: refreshes)
      .on_queue("default")
  end

  it "delegates to grouped refresh scheduler" do
    job.perform_now(update_job.id, refreshes: refreshes)

    expect(Updater::GroupedRefreshScheduler).to have_received(:call).with(update_job: update_job, refreshes: refreshes)
  end
end
