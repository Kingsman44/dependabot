# frozen_string_literal: true

describe Updater::ExistingMergeRequestRefreshScheduler, type: :service do
  subject(:schedule_refreshes) { described_class.call(update_job: update_job) }

  let(:update_job) { create(:update_job) }

  before { ActiveJob::Base.queue_adapter.enqueued_jobs.clear }

  it "enqueues one ungrouped merge request update per job" do
    create_mr(nil, ["rails"])
    create_mr(nil, ["rack"])

    schedule_refreshes

    expect_ungrouped_refresh(["rails"])
    expect_ungrouped_refresh(["rack"])
  end

  it "enqueues one grouped merge request update per job" do
    create_mr("production", %w[rails rack])
    create_mr("development", ["rspec"])

    schedule_refreshes

    expect(UpdateRunnerJob).to have_been_enqueued.exactly(2).times
    expect_grouped_refresh(%w[rails rack], "production")
    expect_grouped_refresh(["rspec"], "development")
  end

  it "passes security update flag for ungrouped merge requests" do
    create_mr(nil, ["rails"], security_update: true)

    schedule_refreshes

    expect_ungrouped_refresh(["rails"], security_updates_only: true)
  end

  it "passes security update flag for grouped merge requests" do
    create_mr("production", ["rails"], security_update: true)

    schedule_refreshes

    expect_grouped_refresh(["rails"], "production", security_updates_only: true)
  end

  it "skips closed merge requests" do
    create_mr(nil, ["rails"], state: "closed")

    schedule_refreshes

    expect(UpdateRunnerJob).not_to have_been_enqueued
  end

  def create_mr(group_name, dependency_names, state: "opened", security_update: false)
    create(
      :merge_request,
      job: update_job,
      project: update_job.project,
      state: state,
      security_update: security_update,
      dependency_group_name: group_name,
      dependency_changes: dependency_names.map { |name| { "name" => name } }
    )
  end

  def expect_ungrouped_refresh(dependency_names, security_updates_only: false)
    expect(UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::MERGE_REQUEST_UPDATE,
      dependency_names: dependency_names,
      updating_pull_request: true,
      security_updates_only: security_updates_only
    )
  end

  def expect_grouped_refresh(dependency_names, group_name, security_updates_only: false)
    expect(UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
      dependency_names: dependency_names,
      dependency_group_to_refresh: group_name,
      updating_pull_request: true,
      security_updates_only: security_updates_only
    )
  end
end
