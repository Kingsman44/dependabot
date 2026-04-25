# frozen_string_literal: true

describe NotifyReleaseJob, type: :job do
  subject(:job) { described_class }

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:project_name) { "project" }
  let(:project) { instance_double(Project, name: project_name) }
  let(:ignore_rules) { false }
  let(:args) do
    {
      dependency_name:,
      package_ecosystem:,
      project_name:,
      ignore_rules:
    }
  end

  before do
    allow(Project).to receive(:find_by!).with(name: project_name).and_return(project)
    allow(Container::Orchestrator).to receive(:call)
  end

  it "queues job in low queue" do
    expect { job.perform_later(**args) }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "triggers updates" do
    job.perform_now(**args)

    expect(Container::Orchestrator).to have_received(:call).with(
      project: project,
      package_ecosystem: package_ecosystem,
      directory: nil,
      task_name: "update_single_dependency",
      task_args: [dependency_name, project_name, package_ecosystem, nil, nil, ignore_rules]
    )
  end
end
