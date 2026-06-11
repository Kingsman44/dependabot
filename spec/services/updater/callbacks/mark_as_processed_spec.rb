# frozen_string_literal: true

describe "Updater::Callbacks::MarkAsProcessed", :integration, type: :job do
  subject(:call_callback) do
    Updater::Callbacks::MarkAsProcessed.call(run: run, payload: payload)
  end

  let(:run) { create(:update_run, :running, job: create(:update_job)) }
  let(:payload) { { "base_commit_sha" => "abc123" } }

  it "marks service runs as processed", :aggregate_failures do
    expect { call_callback }.to have_enqueued_job(PostUpdateHooksJob).with(run.id)

    expect(run.reload).to be_updater_finished
    expect(run.status).to eq(Update::Run::RUNNING)
    expect(run.base_commit_sha).to eq("abc123")
    expect(run.job_token).to be_present
  end

  it "leaves status finalization to update runner job" do
    run.record_failure!(error_type: "error", error_details: { "message" => "failure" })

    call_callback

    expect(run.reload).to be_running
  end

  it "does not process terminal runs twice", :aggregate_failures do
    call_callback

    expect do
      Updater::Callbacks::MarkAsProcessed.call(run: run, payload: { "base_commit_sha" => "def456" })
    end.not_to have_enqueued_job(PostUpdateHooksJob)

    expect(run.reload.base_commit_sha).to eq("abc123")
  end
end
