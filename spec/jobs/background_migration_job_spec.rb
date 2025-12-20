# frozen_string_literal: true

describe BackgroundMigrationJob, type: :job do
  subject(:job) { described_class }

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "runs background migrations" do
    expect { job.perform_now }.not_to raise_error
  end
end
