# frozen_string_literal: true

describe PostUpdateHooksJob, type: :job do
  subject(:perform_job) { described_class.perform_now(run.id) }

  let(:run) { create(:update_run) }
  let(:first_hook) { class_spy(Updater::PostUpdate::VulnerabilityIssueCreation) }
  let(:second_hook) { class_spy(Updater::PostUpdate::ObsoleteVulnerabilityIssueCleanup) }
  let(:third_hook) { class_spy(Updater::PostUpdate::ObsoleteMrCleanup) }

  before do
    stub_const("PostUpdateHooksJob::SERVICES", [first_hook, second_hook, third_hook])
  end

  it "invokes post-update hooks with the run" do
    perform_job

    expect(first_hook).to have_received(:call).with(run: run)
    expect(second_hook).to have_received(:call).with(run: run)
    expect(third_hook).to have_received(:call).with(run: run)
  end

  it "continues running remaining hooks when one hook fails" do
    allow(first_hook).to receive(:call).and_raise(StandardError, "boom")

    expect { perform_job }.not_to raise_error
    expect(second_hook).to have_received(:call).with(run: run)
    expect(third_hook).to have_received(:call).with(run: run)
  end
end
