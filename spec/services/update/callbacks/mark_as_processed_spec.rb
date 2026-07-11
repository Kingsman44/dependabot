# frozen_string_literal: true

describe "Update::Callbacks::MarkAsProcessed", :integration, type: :job do
  subject(:call_callback) do
    Update::Callbacks::MarkAsProcessed.call(run: run, payload: payload)
  end

  let(:run) { create(:update_run, :running, job: create(:update_job)) }
  let(:payload) { { "base_commit_sha" => "abc123" } }

  it "marks service runs as processed", :aggregate_failures do
    expect { call_callback }.not_to have_enqueued_job(Dependencies::PostUpdateHooksJob)

    expect(run.reload).to be_updater_finished
    expect(run.status).to eq(Update::Run::RUNNING)
    expect(run.base_commit_sha).to eq("abc123")
    expect(run.job_token).to be_present
  end

  it "leaves status finalization to update runner job" do
    run.record_failure!("error", error_details: { klass: "StandardError", message: "failure", backtrace: "" })

    call_callback

    expect(run.reload).to be_running
  end

  it "does not process terminal runs twice", :aggregate_failures do
    call_callback

    Update::Callbacks::MarkAsProcessed.call(run: run, payload: { "base_commit_sha" => "def456" })

    expect(run.reload.base_commit_sha).to eq("abc123")
  end
end
