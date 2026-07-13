# frozen_string_literal: true

describe CustomLogger::SimpleLogFormatter do
  subject(:formatted_message) { described_class.new.call("INFO", time, nil, "Updater message") }

  let(:time) { Time.zone.local(2026, 7, 13, 10, 5, 6) }
  let(:timestamp) do
    time.in_time_zone(Rails.application.config.time_zone).strftime(CustomLogger::STANDALONE_MODE_TIME_FORMAT)
  end
  let(:job_id) { nil }

  around do |example|
    with_env("DEPENDABOT_JOB_ID" => job_id) { example.run }
  end

  before do
    allow(AppConfig).to receive(:standalone?).and_return(true)
  end

  it "omits the job marker before a run exists" do
    expect(formatted_message).to eq("#{timestamp} INFO Updater message\n")
  end

  context "with a run ID" do
    let(:job_id) { "123" }

    it "includes the job marker" do
      expect(formatted_message).to eq("#{timestamp} INFO <job_123> Updater message\n")
    end
  end
end
