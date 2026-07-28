# frozen_string_literal: true

describe Update::PostUpdate::ObsoleteMergeRequestCleanup, :integration do
  subject(:cleanup) { described_class.call(update_job: update_job) }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:dependencies) { [dependency(name: "rails", version: "7.1.0")] }

  before do
    update_job.update!(dependencies: dependencies)
    allow(Gitlab::MergeRequest::ObsoleteCloser).to receive(:call)
  end

  context "with a current non-grouped main dependency" do
    let!(:merge_request) do
      create_mr(
        changes: [
          dependency(name: "rails", version: "7.1.0"),
          dependency(name: "rack", version: "99.0.0")
        ]
      )
    end

    it "ignores related changes and closes with the current reason" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).to have_received(:call).with(
        merge_request: merge_request,
        reason: :current
      )
    end
  end

  context "with the same package in different directories" do
    let(:dependencies) do
      [
        dependency(name: "rails", version: "7.2.0", directory: "/api"),
        dependency(name: "rails", version: "7.0.0", directory: "/web")
      ]
    end

    before do
      create_mr(changes: [dependency(name: "rails", version: "7.1.0", directory: "/web")])
    end

    it "keeps the MR for the outdated directory open" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).not_to have_received(:call)
    end
  end

  context "when the main dependency was removed" do
    let(:dependencies) { [dependency(name: "rack", version: "3.0.0")] }
    let!(:merge_request) do
      create_mr(changes: [dependency(name: "rails", version: "7.1.0")])
    end

    it "closes with the removed reason" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).to have_received(:call).with(
        merge_request: merge_request,
        reason: :removed
      )
    end
  end

  context "with a fully current dependency group" do
    let(:dependencies) do
      [
        dependency(name: "rails", version: "7.2.0", directory: "/api", files: ["Gemfile"]),
        dependency(name: "rack", version: "3.0.0", directory: "/web", files: ["gems.rb"])
      ]
    end
    let!(:merge_request) do
      create_mr(
        group: "production",
        changes: [
          dependency(name: "rails", version: "7.1.0", directory: "/api", files: ["Gemfile"]),
          dependency(name: "rack", version: "3.0.0", directory: "/web", files: ["gems.rb"])
        ]
      )
    end

    it "closes the group with the current reason" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).to have_received(:call).with(
        merge_request: merge_request,
        reason: :current
      )
    end
  end

  context "when one grouped dependency remains outdated" do
    let(:dependencies) do
      [
        dependency(name: "rails", version: "7.2.0"),
        dependency(name: "rack", version: "2.9.0")
      ]
    end

    before do
      create_mr(
        group: "production",
        changes: [
          dependency(name: "rails", version: "7.1.0"),
          dependency(name: "rack", version: "3.0.0")
        ]
      )
    end

    it "keeps the grouped MR open" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).not_to have_received(:call)
    end
  end

  context "with current and removed grouped dependencies" do
    let(:dependencies) do
      [
        dependency(name: "rails", version: "7.2.0"),
        dependency(name: "nokogiri", version: "1.18.0")
      ]
    end
    let!(:merge_request) do
      create_mr(
        group: "production",
        changes: [
          dependency(name: "rails", version: "7.1.0"),
          dependency(name: "rack", version: "3.0.0")
        ]
      )
    end

    it "closes the group with the mixed reason" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).to have_received(:call).with(
        merge_request: merge_request,
        reason: :mixed
      )
    end
  end

  context "with an empty dependency snapshot" do
    let(:dependencies) { [] }

    before do
      create_mr(changes: [dependency(name: "rails", version: "7.1.0")])
    end

    it "closes nothing" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).not_to have_received(:call)
    end
  end

  context "with closed and other-job merge requests" do
    let(:other_job) { create(:update_job, project: project, name: "other") }

    before do
      create_mr(changes: [dependency(name: "rails", version: "7.1.0")], state: "closed")
      create_mr(changes: [dependency(name: "rails", version: "7.1.0")], job: other_job)
    end

    it "does not inspect them" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).not_to have_received(:call)
    end
  end

  context "with an unparsable current version" do
    let(:dependencies) { [dependency(name: "rails", version: "not a version!")] }

    before do
      create_mr(changes: [dependency(name: "rails", version: "7.1.0")])
    end

    it "logs and leaves the MR open" do
      cleanup

      expect(Gitlab::MergeRequest::ObsoleteCloser).not_to have_received(:call)
    end
  end

  context "when closing one candidate fails" do
    let(:dependencies) do
      [
        dependency(name: "rails", version: "7.1.0"),
        dependency(name: "rack", version: "3.0.0")
      ]
    end
    let!(:first_mr) { create_mr(changes: [dependency(name: "rails", version: "7.1.0")]) }
    let!(:second_mr) { create_mr(changes: [dependency(name: "rack", version: "3.0.0")]) }

    before do
      allow(Gitlab::MergeRequest::ObsoleteCloser).to receive(:call).and_call_original
      allow(Gitlab::BranchRemover).to receive(:call) do |_project_name, branch|
        raise Gitlab::Error::Error, "failure" if branch == first_mr.branch
      end
      allow(Gitlab::MergeRequest::Commenter).to receive(:call)
    end

    it "continues with the next candidate", :aggregate_failures do
      cleanup

      expect(first_mr.reload.state).to eq("opened")
      expect(second_mr.reload.state).to eq("closed")
    end
  end

  def create_mr(changes:, group: nil, state: "opened", job: update_job)
    create(
      :merge_request,
      project: project,
      job: job,
      state: state,
      main_dependency: group || changes.first.fetch("name"),
      dependency_group_name: group,
      dependency_changes: changes
    )
  end

  def dependency(name:, version:, directory: "/", files: ["Gemfile"], previous_files: [])
    {
      "name" => name,
      "version" => version,
      "directory" => directory,
      "requirements" => requirements(files),
      "previous_requirements" => requirements(previous_files)
    }
  end

  def requirements(files)
    files.map { |file| { "file" => file, "requirement" => ">= 0" } }
  end
end
