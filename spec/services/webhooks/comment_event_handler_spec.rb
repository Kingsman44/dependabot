# frozen_string_literal: true

describe Webhooks::CommentEventHandler, :integration, epic: :services, feature: :webhooks do
  include ActiveJob::TestHelper

  subject(:action) do
    described_class.call(
      discussion_id: discussion_id,
      note: command,
      project_name: project.name,
      mr_iid: mr_iid
    )
  end

  let(:gitlab) { instance_double("Gitlab::Client", rebase_merge_request: nil, resolve_merge_request_discussion: nil) }
  let(:project) { build(:project_with_mr) }
  let(:mr_iid) { project.merge_requests.first.iid }
  let(:job) { Mr::RecreateJob }
  let(:discussion_id) { "11r4" }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(Gitlab::MergeRequest::DiscussionReplier).to receive(:call)
  end

  context "with invalid command", :aggregate_failures do
    let(:command) { "$dependabot test" }
    let(:message) { "Comment did not match command pattern '(?-mix:^\\$dependabot (?<action>rebase|recreate))'" }

    it "skips action" do
      expect(action).to eq({ message: message })
    end
  end

  context "with non existing project" do
    let(:command) { "$dependabot rebase" }

    it "raises error" do
      expect { action }.to raise_error(Mongoid::Errors::DocumentNotFound)
    end
  end

  context "with non existing merge request" do
    let(:command) { "$dependabot rebase" }
    let(:project) { create(:project) }
    let(:mr_iid) { 0 }
    let(:message) { "Merge request is not managed by dependabot" }

    it "raises error and adds reply" do
      expect { action }.to raise_error(message)
      expect(Gitlab::MergeRequest::DiscussionReplier).to have_received(:call).with(
        project_name: project.name,
        discussion_id: discussion_id,
        mr_iid: mr_iid,
        note: ":x: #{message}"
      )
    end
  end

  context "with rebase action", :aggregate_failures do
    let(:project) { create(:project_with_mr) }
    let(:command) { "$dependabot rebase" }

    it "triggers merge request rebase" do
      expect(action).to eq({ rebase_in_progress: true })
      expect(gitlab).to have_received(:rebase_merge_request).with(project.name, mr_iid)
    end

    it "notifies trigger successful" do # rubocop:disable RSpec/ExampleLength
      action

      expect(Gitlab::MergeRequest::DiscussionReplier).to have_received(:call).with(
        project_name: project.name,
        mr_iid: mr_iid,
        discussion_id: discussion_id,
        note: <<~MSG.strip
          :white_check_mark: `dependabot` successfully triggered merge request rebase. :white_check_mark:
          :warning: This command is deprecated and will be removed in the future. Please use built in GitLab `/rebase` command instead! :warning:
        MSG
      )
      expect(gitlab).to have_received(:resolve_merge_request_discussion).with(
        project.name,
        mr_iid,
        discussion_id,
        resolved: true
      )
    end

    it "notifies trigger unsuccessful" do
      allow(gitlab).to receive(:rebase_merge_request).and_raise("error message")

      expect(action).to eq({ rebase_in_progress: false })
      expect(Gitlab::MergeRequest::DiscussionReplier).to have_received(:call).with(
        project_name: project.name,
        mr_iid: mr_iid,
        discussion_id: discussion_id,
        note: ":x: `dependabot` failed to trigger merge request rebase! `error message`"
      )
      expect(gitlab).not_to have_received(:resolve_merge_request_discussion)
    end
  end

  context "with recreate action" do
    let(:project) { create(:project_with_mr) }
    let(:command) { "$dependabot recreate" }

    it "recreates merge request" do
      ActiveJob::Base.queue_adapter = :test

      expect { action }.to have_enqueued_job(job)
        .with(project.name, mr_iid, discussion_id)
        .on_queue("hooks")
    end
  end
end
