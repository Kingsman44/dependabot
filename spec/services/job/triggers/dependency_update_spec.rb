# frozen_string_literal: true

describe Job::Triggers::DependencyUpdate, :integration do
  subject(:service) { described_class }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:update_run) { create(:update_run, job: update_job) }

  before do
    allow(Dependabot::Update::Runner).to receive(:call)
  end

  it "runs dependency updates with run_id only", :aggregate_failures do
    service.call(update_run.id)

    expect(Dependabot::Update::Runner).to have_received(:call).with(
      project_name: project.name,
      package_ecosystem: update_job.package_ecosystem,
      directory: update_job.directory,
      run_id: update_run.id
    )
  end
end
