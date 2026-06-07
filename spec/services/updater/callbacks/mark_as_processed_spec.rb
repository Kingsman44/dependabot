# frozen_string_literal: true

describe "Updater::Callbacks::MarkAsProcessed", :integration, type: :job do
  subject(:call_callback) do
    Updater::Callbacks::MarkAsProcessed.call(run_store: run_store, run: run, payload: payload)
  end

  let(:run_store) { Updater::RunStore.new }
  let(:run) { run_store.create_run!(update_job: create(:update_job)) }
  let(:payload) { { "base_commit_sha" => "abc123" } }

  before do
    Updater::JobTokenIssuer.call(run_store: run_store, run: run)
  end

  it "marks successful runs as processed", :aggregate_failures do
    expect { call_callback }.to have_enqueued_job(PostUpdateHooksJob).with(run.id)

    expect(run.reload.status).to eq(Update::Run::SUCCESS)
    expect(run.base_commit_sha).to eq("abc123")
    expect(run.job_token).to be_nil
  end

  it "marks runs with failures as failed" do
    run_store.record_failure(run, error_type: "error", error_details: { "message" => "failure" })

    call_callback

    expect(run.reload.status).to eq(Update::Run::FAILED)
  end

  it "does not process terminal runs twice", :aggregate_failures do
    call_callback

    expect do
      Updater::Callbacks::MarkAsProcessed.call(
        run_store: run_store, run: run, payload: { "base_commit_sha" => "def456" }
      )
    end.not_to have_enqueued_job(PostUpdateHooksJob)

    expect(run.reload.base_commit_sha).to eq("abc123")
  end
end
