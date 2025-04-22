# frozen_string_literal: true

describe UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:today) { Time.zone.now.to_date }

  let(:args) do
    {
      "project_name" => project.name,
      "package_ecosystem" => package_ecosystem,
      "directory" => "/"
    }
  end

  let(:update_run) do
    project.update_jobs.find_by(package_ecosystem: package_ecosystem, directory: "/").last_run
  end

  before do
    allow(Container::Compose::Runner).to receive(:call)
  end

  around do |example|
    with_env("SETTINGS__DEPLOY_MODE" => "compose") { example.run }
  end

  it { is_expected.to be_retryable UpdaterConfig.job_retries }

  it "queues job on default queue" do
    expect { job.perform_later(args) }.to enqueue_sidekiq_job
      .with(args)
      .on("default")
  end

  it "performs enqueued job", :aggregate_failures do
    job.perform_now(args)

    expect(Container::Compose::Runner).to have_received(:call).with(
      package_ecosystem: package_ecosystem,
      task_name: "update",
      task_args: [*args.values, "", update_run.id.to_s]
    )
  end

  context "when job fails before finishing" do
    before do
      allow(Container::Compose::Runner).to receive(:call).and_raise("premature error")
    end

    it "captures error and saves execution details" do
      expect { job.perform_now(args) }.to raise_error("Update job failed")

      update_run.reload
      project.reload

      expect([update_run.finished_at.to_date, project.last_update_run_at.to_date]).to all(eq(today))
      expect([update_run.status, project.last_run_status]).to all(eq(Update::Run::FAILED))
      expect(update_run.failures.last.message).to eq("premature error")
    end
  end
end
