# frozen_string_literal: true

describe Gitlab::MergeRequest::Creator, :integration do
  subject(:created_mr) do
    described_class.call(
      mr_context: mr_context,
      run: run
    )
  end

  let(:project) { create(:project, jobs_enabled: false) }
  let(:update_job) { create(:update_job, project: project, package_ecosystem: "bundler", directories: ["/"]) }
  let(:run) { create(:update_run, :running, job: update_job, security_updates_only: security_updates_only) }
  let(:security_updates_only) { false }
  let(:payload) { normalizer.deep_kebab_to_snake(JSON.parse(fixture_path.read).fetch("data")) }
  let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/create_pull_request.json") }
  let(:change) { Gitlab::MergeRequest::Change.new(payload: payload, run: run) }
  let(:normalizer) { Object.new.extend(Internal::Helpers::PayloadNormalizer) }
  let(:mr_context) { Gitlab::MergeRequest::Context.new(project: project, config_entry: config_entry, change: change) }
  let(:config_entry) do
    {
      package_ecosystem: "bundler", package_manager: "bundler", name: "main", directory: "/", branch: "main",
      auto_approve: true, auto_merge: { squash: false }, unsubscribe_from_mr: true, custom_labels: ["dependency"],
      assignees: ["john_doe"], reviewers: ["john_smith"], approvers: ["jane_smith"], milestone: "0.0.1",
      branch_name_separator: "-", branch_name_prefix: "deps", branch_name_max_length: 50,
      commit_message_options: { prefix: "dep" }, author_details: { name: "Dependabot" }
    }
  end
  let(:pr_creator) { instance_double(Dependabot::PullRequestCreator, gitlab_creator: gitlab_creator) }
  let(:gitlab_creator) do
    instance_double(
      Dependabot::PullRequestCreator::Gitlab,
      create: gitlab_mr,
      branch_name: branch_name,
      commit_message: change.commit_message
    )
  end
  let(:gitlab_mr) { Gitlab::ObjectifiedHash.new(id: mr_id, iid: mr_iid, web_url: "mr-url", project_id: project.id) }
  let(:mr_id) { Faker::Number.unique.number(digits: 10) }
  let(:mr_iid) { Faker::Number.unique.number(digits: 5) }
  let(:branch_name) { "dependabot-bundler-rails-7.1.0" }
  let(:closed_merge_requests) { [] }
  let(:github_access_token) { "github-token" }
  let(:gitlab) do
    instance_double(
      Gitlab::Client, merge_requests: closed_merge_requests, approve_merge_request: true, accept_merge_request: true,
                      unsubscribe_from_merge_request: true
    )
  end
  let(:upstream_creator_args) do
    {
      base_commit: change.base_commit_sha,
      dependencies: all(be_a(Dependabot::Dependency)),
      files: all(be_a(Dependabot::DependencyFile)),
      credentials: all(be_a(Dependabot::Credential))
    }
  end
  let(:creation_metadata) do
    {
      custom_labels: ["dependency"], branch_name_separator: "-", branch_name_prefix: "deps",
      branch_name_max_length: 50, label_language: true, assignees: [1],
      reviewers: { reviewers: [2], approvers: [3] }, milestone: 4, automerge_candidate: true,
      author_details: { name: "Dependabot" }
    }
  end

  before do
    allow(Vulnerability).to receive(:active_vulnerability).and_return([])
    allow(CredentialsConfig).to receive(:github_access_token).and_return(github_access_token)
    allow(Dependabot::PullRequestCreator).to receive(:new).and_return(pr_creator)
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    allow(Gitlab::UserFinder).to receive(:find).with(["john_doe"]).and_return([1])
    allow(Gitlab::UserFinder).to receive(:find).with(["john_smith"]).and_return([2])
    allow(Gitlab::UserFinder).to receive(:find).with(["jane_smith"]).and_return([3])
    allow(Gitlab::MilestoneFinder).to receive(:find).with(project, "0.0.1").and_return(4)
    allow(Gitlab::LabelCreator).to receive(:call).and_return("severity:high")
    allow(Gitlab::MergeRequest::SupersededCloser).to receive(:call)
    allow(gitlab).to receive(:update_merge_request)
  end

  it "delegates merge request creation to upstream creator" do
    created_mr

    expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(upstream_creator_args))
    expect(gitlab_creator).to have_received(:create)
  end

  it "records the created merge request action" do
    created_mr

    expect(run.merge_request_results.reload.sole).to be_created
  end

  it "closes superseded merge requests after GitLab creates the new merge request" do
    created_mr

    expect(Gitlab::MergeRequest::SupersededCloser).to have_received(:call).with(
      project: project,
      config_entry: config_entry,
      change: change,
      job: run.job,
      new_merge_request: gitlab_mr
    )
  end

  context "with standalone mode", :standalone do
    it "runs superseded cleanup for every created merge request" do
      created_mr

      expect(Gitlab::MergeRequest::SupersededCloser).to have_received(:call).with(
        project: project,
        config_entry: config_entry,
        change: change,
        job: run.job,
        new_merge_request: gitlab_mr
      )
    end

    it "creates a merge request for the change" do
      expect(created_mr).to have_attributes(iid: mr_iid, web_url: "mr-url", branch: branch_name)
      expect(created_mr).to be_persisted
      expect(run.merge_requests.reload).to include(created_mr)
    end
  end

  context "with normalized callback payload" do
    it "passes dependency versions and requirements to upstream creator" do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(dependencies: [have_attributes(previous_version: "7.0.0")])
      )
    end
  end

  context "with mapped package manager" do
    let(:config_entry) { super().merge(package_ecosystem: "npm", package_manager: "npm_and_yarn") }

    it "passes package manager to upstream dependency" do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(dependencies: [have_attributes(package_manager: "npm_and_yarn")])
      )
    end
  end

  context "with grouped create payload" do
    let(:fixture_path) { Rails.root.join("spec/fixtures/updater/callbacks/grouped_create_pull_request.json") }
    let(:config_entry) { super().merge(groups: [dependency_group_config]) }
    let(:dependency_group_config) do
      {
        name: "production-minor-patch",
        applies_to: "version-updates",
        rules: { patterns: ["*"], :"update-types" => %w[minor patch], :"group-by" => "dependency-name" }
      }
    end
    let(:group_rules) do
      { "patterns" => ["*"], "update-types" => %w[minor patch], "group-by" => "dependency-name" }
    end

    it "passes dependency group to upstream creation", :aggregate_failures do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(
          dependency_group: have_attributes(
            name: "production-minor-patch", rules: group_rules, applies_to: "version-updates"
          )
        )
      )
      expect(created_mr.dependency_group_name).to eq("production-minor-patch")
    end
  end

  it "passes supported merge request metadata to upstream creation", :aggregate_failures do
    created_mr

    expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(creation_metadata))
    expect(gitlab).not_to have_received(:update_merge_request)
  end

  it "persists merge request metadata and records the run", :aggregate_failures do
    expect(created_mr).to have_attributes(
      iid: mr_iid,
      main_dependency: "rails",
      branch: branch_name,
      auto_merge: true,
      squash: true,
      security_update: false,
      config_name: "main",
      changed_directories: ["/"]
    )
    expect(created_mr.dependency_changes).to eq(change.dependencies)
    expect(run.reload.merge_requests).to include(created_mr)
  end

  it "keeps the default unlimited merge request budget" do
    created_mr

    expect(run.reload.merge_request_budget).to eq(-1)
  end

  context "with merge request creation budget" do
    let(:run) { create(:update_run, :running, job: update_job, merge_request_budget: 1) }

    it "decrements budget before creating the merge request" do
      created_mr

      expect(run.reload.merge_request_budget).to eq(0)
    end

    context "when upstream creation fails" do
      let(:gitlab_mr) { nil }

      it "releases the reserved budget" do
        expect { created_mr }.to raise_error(
          Gitlab::MergeRequest::CreationFailedError,
          "Failed to create update mr! Check if untracked mr for branch #{gitlab_creator.branch_name} exists!"
        )
        expect(run.reload.merge_request_budget).to eq(1)
      end
    end
  end

  context "when merge request creation budget is exhausted" do
    let(:run) { create(:update_run, :running, job: update_job, merge_request_budget: 0) }

    it "raises a limit error without calling upstream creation" do
      expect { created_mr }.to raise_error(Gitlab::MergeRequest::LimitReached)
      expect(gitlab_creator).not_to have_received(:create)
    end
  end

  context "with security update run" do
    let(:security_updates_only) { true }

    it "persists security update origin" do
      expect(created_mr.security_update).to be(true)
    end
  end

  it "delegates message generation to upstream creator" do
    created_mr

    expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_excluding(:message))
    expect(Dependabot::PullRequestCreator).to have_received(:new).with(
      hash_including(commit_message_options: { prefix: "dep" }, pr_message_footer: include("Dependabot commands"))
    )
  end

  context "without a configured GitHub token" do
    let(:github_access_token) { nil }

    it "uses the static callback message" do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(message: have_attributes(commit_message: change.commit_message, pr_name: change.pr_title))
      )
      expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_excluding(:commit_message_options))
    end
  end

  context "with security commit trailers" do
    let(:config_entry) { super().merge(commit_message_options: security_commit_options) }
    let(:security_commit_options) do
      { trailers: { "Type" => "deps" }, trailers_security: { "Security" => "true" } }
    end
    let!(:vulnerability) do
      create(:vulnerability, package: "rails", vulnerable_version_range: [">= 7.0.0, < 7.1.0"])
    end

    before do
      allow(Vulnerability).to receive(:active_vulnerability)
        .with(advisory_ecosystem: "RUBYGEMS", package: "rails")
        .and_return([vulnerability])
    end

    it "passes security trailers to upstream creator" do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(commit_message_options: hash_including(trailers: { "Security" => "true" }))
      )
    end
  end

  context "with development commit trailers" do
    let(:config_entry) { super().merge(commit_message_options: development_commit_options) }
    let(:development_commit_options) { { trailers_development: { "Development" => "true" } } }
    let(:payload) do
      super().tap do |data|
        data["dependencies"].first["requirements"].first["groups"] = ["development"]
      end
    end

    it "passes development trailers to upstream creator" do
      created_mr

      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(commit_message_options: hash_including(trailers: { "Development" => "true" }))
      )
    end
  end

  it "approves when configured" do
    created_mr

    expect(gitlab).to have_received(:approve_merge_request).with(project.name, mr_iid)
  end

  it "unsubscribes when configured and skips accept in service mode", :aggregate_failures do
    created_mr

    expect(gitlab).not_to have_received(:accept_merge_request)
    expect(gitlab).to have_received(:unsubscribe_from_merge_request).with(project.name, mr_iid)
  end

  context "with vulnerabilities fixed by the update" do
    let!(:vulnerability) do
      create(
        :vulnerability,
        package: "rails",
        advisory_ecosystem: "RUBYGEMS",
        vulnerable_version_range: [">= 7.0.0, < 7.1.0"],
        first_patched_version: [">= 7.1.0"]
      )
    end

    before do
      allow(Vulnerability).to receive(:active_vulnerability)
        .with(advisory_ecosystem: "RUBYGEMS", package: "rails")
        .and_return([vulnerability])
    end

    it "passes and persists vulnerability metadata", :aggregate_failures do
      expect(created_mr.vulnerabilities).to include(vulnerability)
      expect(Dependabot::PullRequestCreator).to have_received(:new).with(
        hash_including(vulnerabilities_fixed: hash_including("rails" => [hash_including("severity" => "HIGH")]))
      )
      expect(gitlab).to have_received(:update_merge_request).with(project.name, mr_iid, add_labels: "severity:high")
    end
  end
end
