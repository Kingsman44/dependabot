# frozen_string_literal: true

describe Gitlab::MergeRequest::SupersededCloser, :integration do
  subject(:close_superseded) do
    described_class.call(
      project: project,
      config_entry: config_entry,
      change: change,
      job: update_job,
      new_merge_request: new_merge_request
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run) { create(:update_run, :running, job: update_job) }
  let(:payload) { normalizer.deep_kebab_to_snake(JSON.parse(fixture_path.read).fetch("data")) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json") }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:config_entry) { { package_ecosystem: "bundler", directories: ["/"] } }
  let(:new_merge_request) { Gitlab::ObjectifiedHash.new(iid: 99, web_url: "new-mr-url") }

  before do
    allow(Gitlab::BranchRemover).to receive(:call)
    allow(Gitlab::MergeRequest::Commenter).to receive(:call)
  end

  context "with standalone mode", :standalone do
    let(:new_merge_request) do
      Gitlab::ObjectifiedHash.new(iid: 99, web_url: "new-mr-url", created_at: Time.current)
    end
    let(:superseded_gitlab_mr) do
      Gitlab::ObjectifiedHash.new(
        iid: 10, source_branch: "superseded-branch", title: "Bump rails from 7.0.0 to 7.0.1",
        web_url: "superseded-mr-url"
      )
    end
    let(:similar_gitlab_mr) do
      Gitlab::ObjectifiedHash.new(
        iid: 11, source_branch: "other-branch", title: "Bump rails-extra from 1.0.0 to 2.0.0",
        web_url: "other-mr-url"
      )
    end
    let(:gitlab) { instance_double(Gitlab::Client, merge_requests: [superseded_gitlab_mr, similar_gitlab_mr]) }

    before do
      allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    end

    it "fetches open GitLab merge requests by dependency title" do
      close_superseded

      expect(gitlab).to have_received(:merge_requests).with(
        project.name, state: "opened", scope: "created_by_me", in: "title", search: "rails",
                      created_before: new_merge_request.created_at
      )
    end

    it "closes matching obsolete GitLab merge requests only", :aggregate_failures do
      close_superseded

      expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, "superseded-branch")
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name, superseded_gitlab_mr.iid, "This merge request has been superseded by new-mr-url"
      )
      expect(Gitlab::BranchRemover).not_to have_received(:call).with(project.name, "other-branch")
    end

    context "with changed files in multiple directories" do
      let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/grouped_create_pull_request.json") }
      let(:payload) do
        normalizer.deep_kebab_to_snake(JSON.parse(fixture_path.read).fetch("data")).except("dependency_group")
      end
      let(:superseded_gitlab_mr) do
        Gitlab::ObjectifiedHash.new(
          iid: 10, source_branch: "superseded-branch", title: "Bump rails from 7.0.0 to 7.1.0 in /web",
          web_url: "superseded-mr-url"
        )
      end
      let(:similar_gitlab_mr) do
        Gitlab::ObjectifiedHash.new(
          iid: 11, source_branch: "other-branch", title: "Bump rails from 7.0.0 to 7.1.0 in /docs",
          web_url: "other-mr-url"
        )
      end

      it "closes titles matching any current changed directory only", :aggregate_failures do
        close_superseded

        expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, "superseded-branch")
        expect(Gitlab::BranchRemover).not_to have_received(:call).with(project.name, "other-branch")
      end
    end
  end

  context "with an older open merge request for the same dependency update" do
    let!(:superseded_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        update_from: "7.0.0",
        update_to: "7.0.1",
        changed_directories: ["/"]
      )
    end

    it "closes the old merge request with a superseded comment", :aggregate_failures do
      close_superseded

      expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.branch)
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name,
        superseded_mr.iid,
        "This merge request has been superseded by new-mr-url"
      )
      expect(superseded_mr.reload.state).to eq("closed")
    end
  end

  context "with the same dependency in another directory" do
    let!(:other_directory_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rails",
        update_from: "7.0.0",
        changed_directories: ["/web"]
      )
    end

    it "keeps the other directory merge request open" do
      close_superseded

      expect(other_directory_mr.reload.state).to eq("opened")
    end
  end

  context "with an older open merge request for another dependency" do
    let!(:other_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "rack",
        update_from: "7.0.0",
        update_to: "3.0.0",
        changed_directories: ["/"]
      )
    end

    it "keeps the unrelated merge request open" do
      close_superseded

      expect(other_mr.reload.state).to eq("opened")
    end
  end

  context "with a grouped dependency update" do
    let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/grouped_create_pull_request.json") }
    let!(:grouped_mr) do
      create(
        :merge_request,
        project: project,
        job: update_job,
        main_dependency: "production-minor-patch",
        dependency_group_name: "production-minor-patch",
        update_from: "7.0.0, 2.2.0",
        update_to: "7.0.1, 2.3.0",
        changed_directories: ["/"]
      )
    end

    it "closes the matching group merge request" do
      close_superseded

      expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, grouped_mr.branch)
    end
  end
end
