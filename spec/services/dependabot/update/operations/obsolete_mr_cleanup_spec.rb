# frozen_string_literal: true

describe Dependabot::Update::Operations::ObsoleteMrCleanup do
  subject(:cleanup) { described_class.call(project, updated_dep, directory) }

  include_context "with dependabot helper"

  let(:project) { Project.new(name: project_name) }
  let(:directory) { "/" }
  let(:gitlab) { instance_double(Gitlab::Client) }
  let(:dep_name) { "config" }

  let(:updated_dep) do
    Dependabot::UpdatedDependency.new(
      dependency: dependency,
      dependency_files: [instance_double(Dependabot::DependencyFile, directory: directory)],
      state: Dependabot::UpdatedDependency::UP_TO_DATE,
      vulnerable: false
    )
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    allow(Gitlab::BranchRemover).to receive(:call)
    allow(Gitlab::MergeRequest::Commenter).to receive(:call)
  end

  context "when dependency is not up to date" do
    let(:updated_dep) do
      Dependabot::UpdatedDependency.new(
        dependency: dependency,
        dependency_files: [instance_double(Dependabot::DependencyFile, directory: directory)],
        state: Dependabot::UpdatedDependency::HAS_UPDATES,
        updated_dependencies: updated_dependencies,
        updated_files: updated_files,
        vulnerable: false,
        auto_merge_rules: auto_merge_rules
      )
    end

    it "does not attempt to close anything" do
      cleanup
      expect(Gitlab::BranchRemover).not_to have_received(:call)
    end
  end

  context "when dry run is enabled" do
    before { allow(DependabotConfig).to receive(:dry_run?).and_return(true) }

    it "does not attempt to close anything" do
      cleanup
      expect(Gitlab::BranchRemover).not_to have_received(:call)
    end
  end

  context "with standalone mode", :standalone do
    let(:obsolete_mr) do
      Gitlab::ObjectifiedHash.new(
        source_branch: "dependabot-bundler-config-2.1.0",
        title: "Bump #{dep_name} from 2.0.0 to 2.1.0",
        iid: Faker::Number.number(digits: 5)
      )
    end

    before do
      allow(gitlab).to receive(:merge_requests).with(
        project_name,
        state: "opened",
        scope: "created_by_me",
        in: "title",
        search: dep_name
      ).and_return(api_results)
    end

    context "when obsolete MRs exist" do
      let(:api_results) { [obsolete_mr] }

      it "closes obsolete merge request via branch removal and comment" do
        cleanup
        expect(Gitlab::BranchRemover).to have_received(:call).with(project_name, obsolete_mr.source_branch)
        expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
          project_name,
          obsolete_mr.iid,
          "This merge request has been closed because the dependency version is up to date."
        )
      end
    end

    context "when no obsolete MRs exist" do
      let(:api_results) { [] }

      it "does not attempt to close anything" do
        cleanup
        expect(Gitlab::BranchRemover).not_to have_received(:call)
        expect(Gitlab::MergeRequest::Commenter).not_to have_received(:call)
      end
    end

    context "when API returns MR with similar but different dependency name" do
      let(:api_results) do
        [Gitlab::ObjectifiedHash.new(
          source_branch: "dependabot-bundler-config-extra-1.0.0",
          title: "Bump #{dep_name}-extra from 1.0.0 to 2.0.0",
          iid: Faker::Number.number(digits: 5)
        )]
      end

      it "filters out non-matching MR and does not close it" do
        cleanup
        expect(Gitlab::BranchRemover).not_to have_received(:call)
      end
    end

    context "with non-root directory" do
      let(:directory) { "/apps/web" }
      let(:api_results) { [obsolete_mr] }
      let(:obsolete_mr) do
        Gitlab::ObjectifiedHash.new(
          source_branch: "dependabot-bundler-apps-web-config-2.1.0",
          title: "Bump #{dep_name} from 2.0.0 to 2.1.0 in /apps/web",
          iid: Faker::Number.number(digits: 5)
        )
      end

      it "matches title with directory suffix and closes MR" do
        cleanup
        expect(Gitlab::BranchRemover).to have_received(:call).with(project_name, obsolete_mr.source_branch)
      end
    end

    context "when GitLab API raises an error during close" do
      let(:api_results) { [obsolete_mr] }
      let(:gitlab_error_response) do
        Gitlab::ObjectifiedHash.new(
          code: 400,
          parsed_response: "Bad Request",
          request: { base_uri: "gitlab.com", path: "/merge_request" }
        )
      end

      before do
        allow(Gitlab::BranchRemover).to receive(:call)
          .and_raise(Gitlab::Error::BadRequest.new(gitlab_error_response))
      end

      it "rescues error and does not raise" do
        expect { cleanup }.not_to raise_error
      end
    end
  end

  context "with service mode", :aggregate_failures, :integration do
    let(:project) { create(:project, name: project_name, config_yaml: raw_config) }
    let(:mr_record) do
      create(
        :merge_request,
        project: project,
        main_dependency: dep_name,
        dependency_file_dir: directory,
        state: "opened",
        branch: "dependabot-bundler-config-2.1.0"
      )
    end

    let(:gitlab_mr_response) { Gitlab::ObjectifiedHash.new(state: "opened") }

    before do
      mr_record
      allow(gitlab).to receive(:merge_request).with(project_name, mr_record.iid).and_return(gitlab_mr_response)
    end

    it "finds obsolete MRs from database and closes them" do
      cleanup
      expect(mr_record.reload.state).to eq("closed")
      expect(Gitlab::BranchRemover).to have_received(:call).with(project_name, mr_record.branch)
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project_name,
        mr_record.iid,
        "This merge request has been closed because the dependency version is up to date."
      )
    end

    context "when MR state is out of sync with GitLab" do
      let(:gitlab_mr_response) { Gitlab::ObjectifiedHash.new(state: "merged") }

      it "syncs DB state and skips branch removal" do
        cleanup
        expect(mr_record.reload.state).to eq("closed")
        expect(Gitlab::BranchRemover).not_to have_received(:call)
      end
    end
  end
end
