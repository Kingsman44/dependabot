# frozen_string_literal: true

describe Vulnerabilities::DbUpdateJob, type: :job do
  subject(:job) { described_class }

  before do
    allow(Github::Vulnerabilities::Fetcher).to receive(:call).and_return([create(:vulnerability)])
  end

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "runs vulnerability sync", :aggregate_failures do
    job.perform_now

    Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS.values.uniq.each do |ecosystem|
      expect(Github::Vulnerabilities::Fetcher).to have_received(:call).with(ecosystem)
    end
  end
end
