# frozen_string_literal: true

describe NotifyReleaseJob, type: :job do
  subject(:job) { described_class }

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:project_name) { "project" }
  let(:ignore_rules) { false }
  let(:container_runner_class) { Container::Compose::Runner }
  let(:args) do
    {
      dependency_name:,
      package_ecosystem:,
      project_name:,
      ignore_rules:
    }
  end

  before do
    allow(container_runner_class).to receive(:call)
  end

  around do |example|
    with_env("SETTINGS__DEPLOY_MODE" => "compose") { example.run }
  end

  it "queues job in low queue" do
    expect { job.perform_later(**args) }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "triggers updates" do
    job.perform_now(**args)

    expect(container_runner_class).to have_received(:call).with(
      package_ecosystem: package_ecosystem,
      task_name: "update_single_dependency",
      task_args: [dependency_name, project_name, package_ecosystem, nil, nil, ignore_rules],
      project_name: project_name
    )
  end
end
