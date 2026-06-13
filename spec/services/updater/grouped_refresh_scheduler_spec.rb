# frozen_string_literal: true

describe Updater::GroupedRefreshScheduler, type: :service do
  subject(:schedule_refreshes) { described_class.call(update_job: update_job) }

  let(:update_job) { create(:update_job) }

  before do
    ActiveJob::Base.queue_adapter.enqueued_jobs.clear
    create_grouped_mr("production", %w[rails rack])
    create_grouped_mr("development", ["rspec"])
    create_grouped_mr("production", ["sidekiq"])
    create_grouped_mr(nil, ["ungrouped"])
    create_grouped_mr("closed", ["closed"], state: "closed")
  end

  def create_grouped_mr(group_name, dependency_names, state: "opened")
    create(
      :merge_request,
      job: update_job,
      project: update_job.project,
      state: state,
      dependency_group_name: group_name,
      dependency_changes: dependency_names.map { |name| { "name" => name } }
    )
  end

  it "enqueues one refresh per open dependency group", :aggregate_failures do
    schedule_refreshes

    expect(UpdateRunnerJob).to have_been_enqueued.exactly(2).times
    expect_refresh(%w[rails rack], "production")
    expect_refresh(["rspec"], "development")
  end

  def expect_refresh(dependency_names, dependency_group_name)
    expect(UpdateRunnerJob).to have_been_enqueued.with(
      update_job.id,
      name: Update::Run::GROUPED_MERGE_REQUEST_REFRESH,
      dependency_names: dependency_names,
      dependency_group_to_refresh: dependency_group_name,
      updating_pull_request: true
    )
  end
end
