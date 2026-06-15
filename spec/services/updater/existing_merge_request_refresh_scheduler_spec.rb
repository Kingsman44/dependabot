# frozen_string_literal: true

describe Updater::ExistingMergeRequestRefreshScheduler, type: :service do
  subject(:schedule_refreshes) { described_class.call(update_job: update_job) }

  let(:update_job) { create(:update_job) }

  before { ActiveJob::Base.queue_adapter.enqueued_jobs.clear }

  it "enqueues one ungrouped merge request update per job" do
    rails_mr = create_mr(nil, ["rails"])
    rack_mr = create_mr(nil, ["rack"])

    schedule_refreshes

    expect_ungrouped_refresh(rails_mr)
    expect_ungrouped_refresh(rack_mr)
  end

  it "enqueues one grouped merge request update per job" do
    production_mr = create_mr("production", %w[rails rack])
    development_mr = create_mr("development", ["rspec"])

    schedule_refreshes

    expect(UpdateRunnerJob).to have_been_enqueued.exactly(2).times
    expect_grouped_refresh(production_mr)
    expect_grouped_refresh(development_mr)
  end

  it "passes security update flag for ungrouped merge requests" do
    merge_request = create_mr(nil, ["rails"], security_update: true)

    schedule_refreshes

    expect_ungrouped_refresh(merge_request, security_updates_only: true)
  end

  it "passes security update flag for grouped merge requests" do
    merge_request = create_mr("production", ["rails"], security_update: true)

    schedule_refreshes

    expect_grouped_refresh(merge_request, security_updates_only: true)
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

  def expect_ungrouped_refresh(merge_request, security_updates_only: false)
    expect(UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::MERGE_REQUEST_UPDATE,
      dependency_names: merge_request.dependency_names,
      target_merge_request_id: merge_request.id,
      security_updates_only: security_updates_only
    )
  end

  def expect_grouped_refresh(merge_request, security_updates_only: false)
    expect(UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
      dependency_names: merge_request.dependency_names,
      dependency_group_to_refresh: merge_request.dependency_group_name,
      target_merge_request_id: merge_request.id,
      security_updates_only: security_updates_only
    )
  end
end
