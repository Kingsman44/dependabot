# frozen_string_literal: true

describe Job::Triggers::DependencyUpdate, :integration do
  subject(:service) { described_class }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:update_run) { create(:update_run, job: update_job) }

  let(:args) do
    {
      project_name: project.name,
      package_ecosystem: "bundler",
      directory: "/",
      run_id: update_run.id.to_s,
      config_name: nil
    }
  end

  before do
    allow(Dependabot::Update::Runner).to receive(:call)
  end

  it "runs dependency updates", :aggregate_failures do
    service.call(*args.values)

    expect(Dependabot::Update::Runner).to have_received(:call).with(**args)
  end
end
