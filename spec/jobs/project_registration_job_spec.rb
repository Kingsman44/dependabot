# frozen_string_literal: true

describe ProjectRegistrationJob, type: :job do
  subject(:job) { described_class }

  before do
    allow(Dependabot::Projects::Registration::Service).to receive(:call)
  end

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "runs job sync" do
    job.perform_now

    expect(Dependabot::Projects::Registration::Service).to have_received(:call)
  end
end
