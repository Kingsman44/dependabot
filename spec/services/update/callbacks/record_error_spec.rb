# frozen_string_literal: true

describe Update::Callbacks::RecordError, :integration, type: :job do
  subject(:call_callback) { described_class.call(run: run, payload: payload) }

  let(:run) { create(:update_run, :running, job: create(:update_job)) }
  let(:payload) { { "error_type" => error_type, "error_details" => error_details } }
  let(:error_type) { "security_update_not_possible" }
  let(:error_details) { { "dependency_name" => "httparty" } }

  it "enqueues vulnerability issue creation for failed security updates" do
    expect { call_callback }
      .to have_enqueued_job(Vulnerabilities::IssueCreationJob).with(run.id, hash_including(dependency_name: "httparty"))
  end

  it "stores raw error details as formatted JSON" do
    call_callback

    expect(run.reload.failures.first.raw_details).to eq(JSON.pretty_generate(dependency_name: "httparty"))
  end

  it "keeps recording failures when vulnerability issue enqueue fails", :aggregate_failures do
    allow(Vulnerabilities::IssueCreationJob).to receive(:perform_later).and_raise(StandardError, "boom")

    expect { call_callback }.not_to raise_error
    expect(run.reload.failures.first).to have_attributes(
      error_type: "security_update_not_possible",
      klass: Update::Failure::UNKNOWN_ERROR_KLASS
    )
  end

  context "with a non-security-update error" do
    let(:error_type) { "git_dependency_file_not_found" }

    it "does not enqueue vulnerability issue creation" do
      expect { call_callback }.not_to have_enqueued_job(Vulnerabilities::IssueCreationJob)
    end
  end
end
