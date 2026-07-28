# frozen_string_literal: true

describe Gitlab::MergeRequest::ObsoleteCloser, :integration do
  subject(:close_obsolete) { described_class.call(merge_request: merge_request, reason: reason) }

  let(:project) { create(:project) }
  let(:merge_request) do
    create(:merge_request, project: project, job: project.update_jobs.first, main_dependency: "rails")
  end
  let(:reason) { :current }

  before do
    allow(Gitlab::BranchRemover).to receive(:call)
    allow(Gitlab::MergeRequest::Commenter).to receive(:call)
  end

  it "deletes the branch, comments, and persists closure", :aggregate_failures do
    allow(merge_request).to receive(:close).and_call_original
    close_obsolete

    expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, merge_request.branch)
    expect(Gitlab::MergeRequest::Commenter).to have_received(:call)
    expect(merge_request).to have_received(:close)
    expect(merge_request.reload.state).to eq("closed")
  end

  it "posts the current-version audit comment" do
    comment = "This merge request has been closed because the current dependency versions already meet " \
              "or exceed its proposed updates."
    close_obsolete

    expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
      project.name, merge_request.iid, comment
    )
  end

  context "when a non-grouped dependency was removed" do
    let(:reason) { :removed }

    it "posts the singular removed audit comment" do
      comment = "This merge request has been closed because this dependency is no longer present " \
                "in the configured dependency files."
      close_obsolete

      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name, merge_request.iid, comment
      )
    end
  end

  context "when a grouped dependency was removed" do
    let(:reason) { :removed }
    let(:merge_request) do
      create(
        :merge_request,
        project: project,
        job: project.update_jobs.first,
        main_dependency: "production",
        dependency_group_name: "production"
      )
    end

    it "posts the plural removed audit comment" do
      comment = "This merge request has been closed because its dependencies are no longer present " \
                "in the configured dependency files."
      close_obsolete

      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name, merge_request.iid, comment
      )
    end
  end

  context "with mixed current and removed changes" do
    let(:reason) { :mixed }

    it "posts the mixed audit comment" do
      comment = "This merge request has been closed because its proposed dependency updates are already " \
                "satisfied or no longer apply to the configured dependency files."
      close_obsolete

      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name, merge_request.iid, comment
      )
    end
  end

  context "when branch deletion fails" do
    before do
      allow(Gitlab::BranchRemover).to receive(:call).and_raise(Gitlab::Error::Error, "failure")
    end

    it "logs the failure and leaves local state open", :aggregate_failures do
      expect { close_obsolete }.not_to raise_error
      expect(Gitlab::MergeRequest::Commenter).not_to have_received(:call)
      expect(merge_request.reload.state).to eq("opened")
    end
  end

  context "when local persistence fails" do
    before do
      allow(merge_request).to receive(:close).and_raise(ActiveRecord::ActiveRecordError, "failure")
    end

    it "logs the failure without escaping", :aggregate_failures do
      expect { close_obsolete }.not_to raise_error
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call)
      expect(merge_request.reload.state).to eq("opened")
    end
  end
end
