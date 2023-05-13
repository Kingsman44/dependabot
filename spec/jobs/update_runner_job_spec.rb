# frozen_string_literal: true

describe UpdateRunnerJob, :integration, type: :job do
  include ActiveJob::TestHelper

  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:package_ecosystem) { "bundler" }

  let(:args) do
    {
      "project_name" => project.name,
      "package_ecosystem" => package_ecosystem,
      "directory" => "/"
    }
  end

  before do
    allow(Update::Routers::DependencyUpdate).to receive(:call)
  end

  it "queues job" do
    expect { job.perform_later(args) }.to have_enqueued_job(job)
      .with(args)
      .on_queue("default")
  end

  it "performs enqued job and saves last enqued time", :aggregate_failures do
    perform_enqueued_jobs { job.perform_later(args) }

    expect(Update::Routers::DependencyUpdate).to have_received(:call).with(*args.values)
  end
end
