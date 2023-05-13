# frozen_string_literal: true

describe NotifyReleaseJob, type: :job do
  include ActiveJob::TestHelper

  subject(:job) { described_class }

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:args) { [dependency_name, package_ecosystem] }

  before do
    allow(Update::Routers::NotifyRelease).to receive(:call)
  end

  it "queues job in hooks queue" do
    expect { job.perform_later(*args) }.to have_enqueued_job(job).on_queue("hooks")
  end

  it "triggers updates" do
    perform_enqueued_jobs { job.perform_later(*args) }

    expect(Update::Routers::NotifyRelease).to have_received(:call).with(dependency_name, package_ecosystem)
  end
end
