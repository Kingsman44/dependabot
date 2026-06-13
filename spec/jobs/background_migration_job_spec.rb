# frozen_string_literal: true

describe BackgroundMigrationJob, type: :job do
  subject(:job) { described_class }

  before do
    allow(BackgroundMigration::Runner).to receive(:call)
  end

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "calls BackgroundMigration::Runner" do
    job.perform_now

    expect(BackgroundMigration::Runner).to have_received(:call)
  end
end
