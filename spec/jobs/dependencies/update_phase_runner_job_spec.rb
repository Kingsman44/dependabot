# frozen_string_literal: true

describe Dependencies::UpdatePhaseRunnerJob, type: :job do
  subject(:perform_job) { described_class.perform_now(batch, context) }

  let(:update_job) { create(:update_job) }
  let(:context) { { event: :finish } }
  let(:batch) do
    instance_double(
      GoodJob::Batch,
      properties: {
        update_job_id: update_job.id,
        next_phase: Update::Schedulers::UpdateCycleScheduler::PHASE_VERSION_UPDATE
      }
    )
  end

  before do
    allow(Update::Schedulers::UpdateCycleScheduler).to receive(:call)
  end

  it "advances the update cycle to the next phase" do
    perform_job

    expect(Update::Schedulers::UpdateCycleScheduler).to have_received(:call).with(
      update_job: update_job,
      phase: Update::Schedulers::UpdateCycleScheduler::PHASE_VERSION_UPDATE
    )
  end

  context "with success callback event" do
    let(:context) { { event: :success } }

    it "advances the update cycle" do
      perform_job

      expect(Update::Schedulers::UpdateCycleScheduler).to have_received(:call)
    end
  end

  context "with discard callback event" do
    let(:context) { { event: :discard } }

    it "does not advance the update cycle" do
      perform_job

      expect(Update::Schedulers::UpdateCycleScheduler).not_to have_received(:call)
    end
  end
end
