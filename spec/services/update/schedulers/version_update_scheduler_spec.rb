# frozen_string_literal: true

describe Update::Schedulers::VersionUpdateScheduler, type: :service do
  subject(:schedule_update) { described_class.call(update_job: update_job) }

  let(:update_job) { create(:update_job) }

  before { ActiveJob::Base.queue_adapter.enqueued_jobs.clear }

  it "enqueues the standard version update run" do
    schedule_update

    expect(Dependencies::UpdateRunnerJob).to have_been_enqueued.with(update_job.id, name: Update::Run::VERSION_UPDATE)
  end
end
