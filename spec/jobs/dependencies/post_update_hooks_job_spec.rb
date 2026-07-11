# frozen_string_literal: true

describe Dependencies::PostUpdateHooksJob, type: :job do
  subject(:perform_job) { described_class.perform_now(batch, context) }

  let(:update_job) { create(:update_job) }
  let(:context) { { event: :finish } }
  let(:batch) { instance_double(GoodJob::Batch, properties: { update_job_id: update_job.id }) }

  before do
    allow(Update::PostUpdate::ObsoleteVulnerabilityIssueCleanup).to receive(:call).with(update_job: update_job)
  end

  it "triggers the obsolete vulnerability issue cleanup hook" do
    perform_job

    expect(Update::PostUpdate::ObsoleteVulnerabilityIssueCleanup).to have_received(:call).with(update_job: update_job)
  end

  context "with a non-finish callback event" do
    let(:context) { { event: :success } }

    it "does not invoke hooks" do
      perform_job

      expect(Update::PostUpdate::ObsoleteVulnerabilityIssueCleanup).not_to have_received(:call)
    end
  end
end
