# frozen_string_literal: true

describe Dependencies::PostUpdateHooksJob, type: :job do
  subject(:perform_job) { described_class.perform_now(batch, context) }

  let(:update_job) { create(:update_job) }
  let(:context) { { event: :finish } }
  let(:batch) { instance_double(GoodJob::Batch, properties: { update_job_id: update_job.id }) }
  let(:first_hook) { class_spy(Update::PostUpdate::VulnerabilityIssueCreation) }
  let(:second_hook) { class_spy(Update::PostUpdate::ObsoleteVulnerabilityIssueCleanup) }
  let(:third_hook) { class_spy(Update::PostUpdate::ObsoleteMrCleanup) }

  before do
    stub_const("Dependencies::PostUpdateHooksJob::SERVICES", [first_hook, second_hook, third_hook])
  end

  it "invokes post-update hooks with the cycle job" do
    perform_job

    expect(first_hook).to have_received(:call).with(update_job: update_job)
    expect(second_hook).to have_received(:call).with(update_job: update_job)
    expect(third_hook).to have_received(:call).with(update_job: update_job)
  end

  it "continues running remaining hooks when one hook fails" do
    allow(first_hook).to receive(:call).and_raise(StandardError, "boom")

    expect { perform_job }.not_to raise_error
    expect(second_hook).to have_received(:call).with(update_job: update_job)
    expect(third_hook).to have_received(:call).with(update_job: update_job)
  end

  context "with a non-finish callback event" do
    let(:context) { { event: :success } }

    it "does not invoke hooks" do
      perform_job

      expect(first_hook).not_to have_received(:call)
    end
  end
end
