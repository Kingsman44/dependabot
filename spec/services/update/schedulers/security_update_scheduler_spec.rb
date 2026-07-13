# frozen_string_literal: true

describe Update::Schedulers::SecurityUpdateScheduler, type: :service do
  subject(:schedule_security_update) { described_class.call(update_job: update_job) }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:dependencies) { [{ "name" => "rails", "version" => "1.0.0", "requirements" => [] }] }
  let(:target_names) { %w[rails rack] }

  before do
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    update_job.update!(dependencies: dependencies)
    allow(Update::TargetDependencies).to receive(:call).with(update_job).and_return(target_names)
  end

  it "enqueues a security-only run for target dependencies" do
    schedule_security_update

    expect(Dependencies::UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::SECURITY_UPDATE,
      dependency_names: target_names,
      security_updates_only: true
    )
  end

  context "without a dependency snapshot" do
    let(:dependencies) { [] }

    it "skips target selection and enqueueing", :aggregate_failures do
      schedule_security_update

      expect(Update::TargetDependencies).not_to have_received(:call)
      expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
    end
  end

  context "with an unsupported ecosystem" do
    before do
      update_job.update!(package_ecosystem: "docker")
    end

    it "skips target selection and enqueueing", :aggregate_failures do
      schedule_security_update

      expect(Update::TargetDependencies).not_to have_received(:call)
      expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
    end
  end

  context "with security updates disabled" do
    before do
      update_config(security_updates: false)
    end

    it "skips target selection and enqueueing", :aggregate_failures do
      schedule_security_update

      expect(Update::TargetDependencies).not_to have_received(:call)
      expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
    end
  end

  context "without target dependencies" do
    let(:target_names) { [] }

    it "does not enqueue a run" do
      schedule_security_update

      expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
    end
  end

  def update_config(attrs)
    entry = project.configuration.updates.first.merge(attrs)
    project.configuration.update!(updates: [entry])
  end
end
