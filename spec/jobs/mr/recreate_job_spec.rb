# frozen_string_literal: true

describe Mr::RecreateJob, type: :job do
  subject(:job) { described_class }

  include_context "with dependabot helper"

  let(:container_runner) { Container::Compose::Runner }
  let(:discussion_replier) { Gitlab::MergeRequest::DiscussionReplier }

  let(:project) { create(:project_with_mr) }
  let(:mr) { project.merge_requests.first }
  let(:discussion_id) { 123 }

  before do
    allow(Gitlab::MergeRequest::DiscussionReplier).to receive(:call)
    allow(container_runner).to receive(:call)
  end

  around do |example|
    with_env("SETTINGS__DEPLOY_MODE" => "compose") { example.run }
  end

  def expect_comment_reply(message)
    expect(discussion_replier).to have_received(:call).with(
      project_name: project.name,
      mr_iid: mr.iid,
      discussion_id: discussion_id,
      note: message
    )
  end

  it { is_expected.to be_retryable false }

  context "without errors", :integration do
    it "recreates merge request and replies mr status" do
      job.perform_now(project.name, mr.iid, discussion_id)

      expect_comment_reply(<<~MSG.strip)
        :warning: `dependabot-gitlab` is recreating merge request. All changes will be overwritten! :warning:
      MSG
      expect(container_runner).to have_received(:call).with(
        package_ecosystem: mr.package_ecosystem,
        task_name: "recreate_mr",
        task_args: [project.name, mr.iid, discussion_id]
      )
    end
  end

  context "with errors", :integration do
    before do
      allow(container_runner).to receive(:call).and_raise("error")
    end

    it "replies recreate failure" do
      expect { job.perform_now(project.name, mr.iid, discussion_id) }.to raise_error("error")
      expect_comment_reply(":x: `dependabot-gitlab` failed to recreate merge request. :x:\n\n```\nerror\n```")
    end
  end
end
