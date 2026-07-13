# frozen_string_literal: true

describe Mr::UpdateJob, :integration, type: :job do
  subject(:job) { described_class }

  include_context "with dependabot helper"

  let(:gitlab) { instance_double(Gitlab::Client, merge_request: gitlab_mr, rebase_merge_request: nil) }
  let(:update_runner) { Dependencies::UpdateRunnerJob }

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
          rebase-strategy:
            strategy: #{rebase_strategy}
            with-assignee: #{assignee}
    YAML
  end

  let(:project) do
    create(
      :project_with_mr,
      config_yaml: config_yaml,
      dependency: "config",
      commit_message: "original-commit",
      branch: branch
    )
  end

  let(:mr) { project.merge_requests.first }
  let(:state) { "opened" }
  let(:branch) { "update-branch" }
  let(:rebase_strategy) { "auto" }
  let(:assignee) { "dependabot" }
  let(:conflicts) { false }
  let(:discussion_id) { nil }
  let(:ecosystem_update) { false }
  let(:dependency_group_name) { nil }
  let(:dependency_changes) { nil }
  let(:security_update) { false }

  let(:gitlab_mr) do
    Gitlab::ObjectifiedHash.new({
      "iid" => mr.iid,
      "state" => state,
      "web_url" => "url",
      "has_conflicts" => conflicts,
      "assignee" => { "username" => "dependabot" }
    })
  end

  def perform_job
    job.perform_now(project.name, mr.iid, ecosystem_update: ecosystem_update)
  end

  def expect_mr_recreated
    expect(gitlab).not_to have_received(:rebase_merge_request)
    expect(update_runner).to have_been_enqueued.with(
      mr.job.id,
      name: Update::Run::MERGE_REQUEST_UPDATE,
      dependency_names: mr.dependency_names,
      target_merge_request_id: mr.id,
      security_updates_only: mr.security_update,
      ignore_rules: true
    )
  end

  def expect_grouped_mr_recreated
    expect(gitlab).not_to have_received(:rebase_merge_request)
    expect(update_runner).to have_been_enqueued.with(
      mr.job.id,
      name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
      dependency_names: mr.dependency_names,
      target_merge_request_id: mr.id,
      security_updates_only: mr.security_update,
      ignore_rules: true,
      dependency_group_to_refresh: mr.dependency_group_name
    )
  end

  def expect_mr_skipped
    expect(gitlab).not_to have_received(:rebase_merge_request)
    expect(update_runner).not_to have_been_enqueued
  end

  def expect_mr_rebased
    expect(gitlab).to have_received(:rebase_merge_request).with(project.name, mr.iid)
    expect(update_runner).not_to have_been_enqueued
  end

  before do
    clear_enqueued_jobs
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    mr.update!(
      job: project.update_jobs.first,
      dependency_group_name: dependency_group_name,
      dependency_changes: dependency_changes || mr.dependency_changes,
      security_update: security_update
    )
  end

  context "with associated job configuration" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directory: "/"
            name: job-config
            schedule:
              interval: weekly
            rebase-strategy:
              strategy: auto
              with-assignee: dependabot
          - package-ecosystem: bundler
            directory: "/"
            name: mr-config
            schedule:
              interval: weekly
            rebase-strategy:
              strategy: all
              with-assignee: dependabot
      YAML
    end
    let(:ecosystem_update) { true }

    before do
      mr.job.update!(name: "job-config")
      mr.update!(config_name: "mr-config")
      perform_job
    end

    it("uses the job entry instead of the MR identity") { expect_mr_skipped }
  end

  context "without an associated job" do
    before do
      mr.update!(job: nil)
      perform_job
    end

    it("falls back to the MR identity") { expect_mr_rebased }
  end

  context "with successfull update", :aggregate_failures do
    before { perform_job }

    context "with non ecosystem update trigger" do
      context "without recreate and conflicts" do
        it("rebases mr") { expect_mr_rebased }
      end

      context "with merge request conflicts" do
        let(:conflicts) { true }

        it("recreates mr") { expect_mr_recreated }

        context "with security update merge request" do
          let(:security_update) { true }

          it("recreates mr with security flag") { expect_mr_recreated }
        end

        context "with grouped merge request" do
          let(:dependency_group_name) { "production" }
          let(:dependency_changes) { [{ "name" => "rails" }, { "name" => "rack" }] }

          it("recreates grouped mr") { expect_grouped_mr_recreated }
        end
      end
    end

    context "with ecosystem update trigger" do
      let(:ecosystem_update) { true }

      context "without conflicts" do
        it("skips mr") { expect_mr_skipped }
      end

      context "with conflicts" do
        let(:conflicts) { true }

        it("recreates mr") { expect_mr_recreated }
      end

      context "with 'all' strategy and no conflicts" do
        let(:rebase_strategy) { "all" }

        it("rebases mr") { expect_mr_rebased }
      end
    end
  end

  context "with unsuccessfull update" do
    let(:conflicts) { true }

    before { perform_job }

    context "with merge request already merged" do
      let(:state) { "merged" }

      it("skips mr") { expect_mr_skipped }
    end

    context "with different assignee" do
      let(:assignee) { "test-user1" }

      it("skips mr") { expect_mr_skipped }
    end
  end
end
