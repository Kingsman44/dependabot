# frozen_string_literal: true

describe Mr::RecreateJob, type: :job do
  subject(:job) { described_class }

  include_context "with dependabot helper"

  let(:update_runner) { Dependencies::UpdateRunnerJob }
  let(:discussion_replier) { Gitlab::MergeRequest::DiscussionReplier }
  let(:project) { create(:project_with_mr) }
  let(:mr) { project.merge_requests.first }
  let(:discussion_id) { 123 }
  let(:dependency_group_name) { nil }
  let(:dependency_changes) { nil }
  let(:security_update) { false }

  before do
    clear_enqueued_jobs
    mr.update!(
      job: project.update_jobs.first,
      dependency_group_name: dependency_group_name,
      dependency_changes: dependency_changes || mr.dependency_changes,
      security_update: security_update
    )
    allow(discussion_replier).to receive(:call)
  end

  def perform_job
    job.perform_now(project.name, mr.iid, discussion_id)
  end

  def expect_comment_reply(message)
    expect(discussion_replier).to have_received(:call).with(
      project_name: project.name,
      mr_iid: mr.iid,
      discussion_id: discussion_id,
      note: message
    )
  end

  def expect_refresh_enqueued(args = {})
    expect(update_runner).to have_been_enqueued.with(
      mr.job.id,
      {
        name: Update::Run::MERGE_REQUEST_UPDATE,
        dependency_names: mr.dependency_names,
        target_merge_request_id: mr.id,
        security_updates_only: mr.security_update,
        ignore_rules: true
      }.merge(args)
    )
  end

  context "without errors", :integration do
    it "enqueues merge request refresh and replies status", :aggregate_failures do
      perform_job

      expect_comment_reply(<<~MSG.strip)
        :warning: `dependabot-gitlab` is recreating merge request. All changes will be overwritten! :warning:
      MSG
      expect_comment_reply(":white_check_mark: `dependabot-gitlab` queued merge request recreation.")
      expect_refresh_enqueued
    end

    context "with security update merge request" do
      let(:security_update) { true }

      it "passes security refresh arguments" do
        perform_job

        expect_refresh_enqueued(security_updates_only: true)
      end
    end

    context "with grouped merge request" do
      let(:dependency_group_name) { "production" }
      let(:dependency_changes) { [{ "name" => "rails" }, { "name" => "rack" }] }

      it "passes group refresh arguments" do
        perform_job

        expect_refresh_enqueued(
          name: Update::Run::GROUPED_MERGE_REQUEST_UPDATE,
          dependency_group_to_refresh: "production"
        )
      end
    end
  end

  context "with errors", :integration do
    before do
      allow(update_runner).to receive(:perform_later).and_raise("error")
    end

    it "replies recreate failure" do
      perform_job

      expect_comment_reply(":x: `dependabot-gitlab` failed to recreate merge request. :x:\n\n```\nerror\n```")
    end
  end
end
