# frozen_string_literal: true

describe Dependencies::PackageUpdateJob, type: :job do
  subject(:job) { described_class }

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:project) { create(:project) }
  let(:project_name) { project.name }
  let(:update_job) { project.update_jobs.first }
  let(:ignore_rules) { false }
  let(:args) do
    {
      dependency_name: dependency_name,
      package_ecosystem: package_ecosystem,
      project_name: project_name,
      ignore_rules: ignore_rules
    }
  end

  before do
    clear_enqueued_jobs
  end

  it "queues job in low queue" do
    expect { job.perform_later(**args) }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "triggers a targeted upstream update" do
    job.perform_now(**args)

    expect(Dependencies::UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      dependency_names: [dependency_name],
      ignore_rules: false
    )
  end

  context "with ignore rules bypass" do
    let(:ignore_rules) { true }

    it "forwards the bypass flag to the upstream update" do
      job.perform_now(**args)

      expect(Dependencies::UpdateRunnerJob).to have_been_enqueued.with(
        update_job.id,
        dependency_names: [dependency_name],
        ignore_rules: true
      )
    end
  end
end
