# frozen_string_literal: true

describe Container::Rake::Runner do
  subject(:run_command) do
    described_class.call(
      package_ecosystem: "bundler",
      command: command,
      env_vars: env_vars,
      project_name: "test-project"
    )
  end

  let(:command) { "update_files" }
  let(:env_vars) do
    {
      "DEPENDABOT_JOB_ID" => "123",
      "DEPENDABOT_JOB_TOKEN" => "job-token",
      "DEPENDABOT_API_URL" => "http://localhost:3000/api/internal",
      "DEPENDABOT_JOB_PATH" => "/tmp/dependabot/job.json",
      "STANDALONE_PROJECT_NAME" => "test-project",
      "STANDALONE_PACKAGE_ECOSYSTEM" => "bundler",
      "STANDALONE_DIRECTORY" => "/",
      "STANDALONE_CONFIG_NAME" => "default"
    }
  end

  let(:wait_thr) do
    instance_double(Process::Waiter, value: instance_double(Process::Status, success?: true, exitstatus: 0))
  end

  let(:stdin) { instance_double(IO) }
  let(:err) { instance_double(IO, read: "") }
  let(:out) { instance_double(IO) }

  before do
    allow(Open3).to receive(:popen3).and_yield(stdin, out, err, wait_thr)
    allow(Thread).to receive(:new).and_yield.and_return(instance_double(Thread, value: err.read))
    allow(out).to receive(:map).and_return([])
  end

  it "executes the updater command with the upstream env contract" do
    run_command

    expect(Open3).to have_received(:popen3).with(
      hash_including(env_vars),
      "bundle exec rake dependabot:test_update_files"
    )
  end
end
