# frozen_string_literal: true

describe State::ProjectConfigurationSyncJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }

  before do
    allow(Dependabot::Projects::Creator).to receive(:call).and_return(project)
    allow(Cron::JobSync).to receive(:call)
  end

  it "queues job in high queue" do
    expect { job.perform_later(project.id) }.to have_enqueued_job(described_class).on_queue("high")
  end

  it "syncs project configuration and cron jobs" do
    job.perform_now(project.id)

    expect(Dependabot::Projects::Creator).to have_received(:call)
      .with(project.name, access_token: project.gitlab_access_token)
    expect(Cron::JobSync).to have_received(:call).with(project)
  end
end
