# frozen_string_literal: true

describe UpdateRunnerJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }
  let(:today) { Time.zone.now.to_date }

  let(:update_job) { project.update_jobs.first }

  let(:update_run) do
    update_job.last_run
  end

  before do
    allow(Container::Compose::Runner).to receive(:call)
  end

  around do |example|
    with_env("SETTINGS__DEPLOY_MODE" => "compose") { example.run }
  end

  it "queues job on default queue" do
    expect { job.perform_later(update_job.id) }.to have_enqueued_job(described_class)
      .with(update_job.id)
      .on_queue("default")
  end

  it "performs enqueued job", :aggregate_failures do
    job.perform_now(update_job.id)

    expect(Container::Compose::Runner).to have_received(:call).with(
      package_ecosystem: package_ecosystem,
      task_name: "update",
      task_args: [project.name, package_ecosystem, "/", "", update_run.id.to_s]
    )
  end

  context "when job fails before finishing" do
    before do
      allow(Container::Compose::Runner).to receive(:call).and_raise("premature error")
    end

    it "captures error and saves execution details" do
      job.perform_now(update_job.id)

      update_run.reload
      project.reload

      expect([update_run.finished_at.to_date, project.last_update_run_at.to_date]).to all(eq(today))
      expect([update_run.status, project.last_run_status]).to all(eq(Update::Run::FAILED))
      expect(update_run.failures.last.message).to eq("premature error")
    end
  end
end
