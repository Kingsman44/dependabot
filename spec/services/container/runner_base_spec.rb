# frozen_string_literal: true

describe Container::RunnerBase do
  subject(:processor) { runner.send(:updater_log_processor) }

  let(:runner) do
    described_class.new(
      run: run,
      internal_api_url: "http://localhost:3000/api/internal",
      command: "update_files"
    )
  end

  let(:run) { instance_double(Update::Run, job: update_job) }
  let(:update_job) { instance_double(Update::Job, package_ecosystem: "bundler", project: project) }
  let(:project) { instance_double(Project, name: "project") }

  before do
    allow($stdout).to receive(:print)
  end

  it "formats updater log lines with the canonical formatter" do
    processor.call("2026/06/10 07:12:27 INFO <job_1> Starting job processing\n")

    expect($stdout).to have_received(:print).with(
      a_string_matching(/2026-06-10 07:12:27.*INFO\s+-- .*Starting job processing\n/m)
    )
  end

  it "drops the updater job marker from formatted messages" do
    processor.call("2026/06/10 07:12:27 INFO <job_1> Starting job processing\n")

    expect($stdout).to have_received(:print).with(satisfy { |message| message.exclude?("<job_1>") })
  end

  it "parses updater log timestamps as UTC" do
    parsed_log = runner.send(:parse_updater_log, "2026/06/10 07:12:27 INFO <job_1> Starting job processing\n")

    expect(parsed_log[:time].time_zone.name).to eq("UTC")
    expect(parsed_log[:time].utc_offset).to eq(0)
  end

  it "prints unmatched log lines without formatting" do
    raw_line = "raw container output\n"
    processor.call(raw_line)

    expect($stdout).to have_received(:print).with(raw_line)
  end
end
