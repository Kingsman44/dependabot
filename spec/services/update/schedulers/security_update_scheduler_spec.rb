# frozen_string_literal: true

describe Update::Schedulers::SecurityUpdateScheduler, type: :service do
  subject(:schedule_backfill) { described_class.call(update_job: update_job) }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:dependencies) { [direct_dependency("rails"), indirect_dependency("rack"), indirect_dependency("sidekiq")] }

  before do
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    update_job.update!(dependencies: dependencies)
    create_vulnerability("rails")
    create_vulnerability("rack")
  end

  it "enqueues vulnerable indirect dependencies excluded by direct-only allow rules" do
    update_config(allow: [{ dependency_type: "direct" }])

    schedule_backfill

    expect_backfill_enqueued(["rack"])
  end

  it "ignores non-vulnerable dependencies" do
    update_config(allow: [{ dependency_type: "direct" }])

    schedule_backfill

    expect(expect_enqueued_args).not_to include("sidekiq")
  end

  it "skips backfill when allow rules cover all dependency types" do
    update_config(allow: [{ dependency_type: "all" }])

    schedule_backfill

    expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
  end

  it "skips backfill when direct and indirect allow rules cover dependencies" do
    update_config(allow: [{ dependency_type: "direct" }, { dependency_type: "indirect" }])

    schedule_backfill

    expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
  end

  it "honors disabled security updates" do
    update_config(security_updates: false)

    schedule_backfill

    expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
  end

  it "treats update-type restricted allow rules as not guaranteed coverage" do
    update_config(allow: [{ dependency_type: "direct", update_types: ["version-update:semver-patch"] }])

    schedule_backfill

    expect_backfill_enqueued(%w[rails rack])
  end

  context "without a dependency snapshot" do
    let(:dependencies) { [] }

    it "does not enqueue a backfill run" do
      schedule_backfill

      expect(Dependencies::UpdateRunnerJob).not_to have_been_enqueued
    end
  end

  def update_config(attrs)
    config_entry = project.configuration.updates.first.merge(attrs)
    project.configuration.update!(updates: [config_entry])
  end

  def create_vulnerability(package)
    create(:vulnerability, package: package, vulnerable_version_range: ["< 2.0.0"])
  end

  def direct_dependency(name)
    dependency(name, requirements: [{ "file" => "Gemfile", "requirement" => ">= 0" }])
  end

  def indirect_dependency(name)
    dependency(name, requirements: [])
  end

  def dependency(name, requirements:)
    { "name" => name, "version" => "1.0.0", "requirements" => requirements }
  end

  def expect_enqueued_args
    ActiveJob::Base.queue_adapter.enqueued_jobs.to_s
  end

  def expect_backfill_enqueued(dependency_names)
    expect(Dependencies::UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::SECURITY_UPDATE,
      dependency_names: dependency_names,
      security_updates_only: true
    )
  end
end
