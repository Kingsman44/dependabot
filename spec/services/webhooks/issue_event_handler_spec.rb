# frozen_string_literal: true

describe Webhooks::IssueEventHandler, :integration do
  subject(:issue_handler) { described_class.call(project_name: project.name, issue_iid: vulnerability_issue.iid) }

  let(:status) { "opened" }
  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:vulnerability_issue) do
    create(:vulnerability_issue, project: project, update_job: update_job, status: status)
  end

  context "with existing open vulnerability issue" do
    it "updates status to closed" do
      expect(issue_handler).to be(true)
      expect(vulnerability_issue.reload.status).to eq("closed")
    end
  end

  context "without existing vulnerability issue" do
    let(:status) { "closed" }

    it "skips status update" do
      expect(issue_handler).to eq({ message: "Vulnerability issue not found", skipped: true })
    end
  end
end
