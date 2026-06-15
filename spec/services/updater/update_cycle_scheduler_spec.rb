# frozen_string_literal: true

describe Updater::UpdateCycleScheduler, type: :service do
  subject(:schedule_cycle) { described_class.call(update_job: update_job, **phase_options) }

  let(:update_job) { create(:update_job) }
  let(:phase_options) { {} }
  let(:batch) { instance_double(GoodJob::Batch) }

  before do
    allow(GoodJob::Batch).to receive(:new).and_return(batch)
    allow(batch).to receive_messages(add: nil, enqueue: nil)
    allow(batch).to receive(:add).and_yield
    allow_batch_writers
    allow(Updater::ExistingMergeRequestRefreshScheduler).to receive(:call)
    allow(Updater::VersionUpdateScheduler).to receive(:call)
    allow(Updater::SecurityBackfillScheduler).to receive(:call)
  end

  it "starts scheduled cycles at the version update phase" do
    schedule_cycle

    expect(batch).to have_received(:on_success=).with("UpdateCyclePhaseJob")
    expect(batch).to have_received(:properties=).with(hash_including(phase: "version_update"))
    expect(Updater::VersionUpdateScheduler).to have_received(:call).with(update_job: update_job)
    expect(Updater::ExistingMergeRequestRefreshScheduler).not_to have_received(:call)
  end

  context "with explicit refresh phase" do
    let(:phase_options) { { phase: described_class::PHASE_REFRESH } }

    it "keeps the targeted merge request refresh phase available" do
      schedule_cycle

      expect(batch).to have_received(:on_finish=).with("UpdateCyclePhaseJob")
      expect(batch).to have_received(:properties=).with(hash_including(phase: "refresh"))
      expect(Updater::ExistingMergeRequestRefreshScheduler).to have_received(:call).with(update_job: update_job)
    end
  end

  context "with version update phase" do
    let(:phase_options) { { phase: described_class::PHASE_VERSION_UPDATE } }

    it "creates the version phase batch" do
      schedule_cycle

      expect(batch).to have_received(:on_success=).with("UpdateCyclePhaseJob")
      expect(batch).to have_received(:properties=).with(hash_including(next_phase: "security_backfill"))
      expect(Updater::VersionUpdateScheduler).to have_received(:call).with(update_job: update_job)
    end
  end

  context "with security backfill phase" do
    let(:phase_options) { { phase: described_class::PHASE_SECURITY_UPDATE } }

    it "creates the terminal security phase batch" do
      schedule_cycle

      expect(batch).to have_received(:on_finish=).with("PostUpdateHooksJob")
      expect(batch).to have_received(:properties=).with(hash_including(phase: "security_backfill"))
      expect(Updater::SecurityBackfillScheduler).to have_received(:call).with(update_job: update_job)
    end
  end

  it "preserves scalar phase properties" do
    schedule_cycle

    expect(batch).to have_received(:properties=).with(hash_including(update_job_id: update_job.id))
  end

  def allow_batch_writers
    allow(batch).to receive(:description=)
    allow(batch).to receive(:on_finish=)
    allow(batch).to receive(:on_success=)
    allow(batch).to receive(:properties=)
  end
end
