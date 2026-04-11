# frozen_string_literal: true

describe Gitlab::MergeRequest::Creator, :integration do
  subject(:creator_call) do
    described_class.call(
      project: project,
      fetcher: fetcher,
      config_entry: config_entry,
      updated_dependency: updated_dependency,
      credentials: credentials,
      target_project_id: nil
    )
  end

  include_context "with dependabot helper"

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
          assignees:
            - john_doe
          reviewers:
            - john_smith
          approvers:
            - jane_smith
          milestone: "0.0.1"
    YAML
  end

  let(:pr_creator) { instance_double(Dependabot::PullRequestCreator, gitlab_creator: gitlab_creator) }

  let(:gitlab) { instance_double(Gitlab::Client) }
  let(:gitlab_creator) do
    instance_double(
      Dependabot::PullRequestCreator::Gitlab,
      create: mr,
      branch_name: source_branch,
      commit_message: commit_message
    )
  end

  let(:project) { create(:project, config_yaml: config_yaml, name: project_name, forked_from_id: 1) }

  let(:credentials) { Credentials.call(nil, with_secrets: true) }
  let(:config_entry) { project.configuration.entry(package_ecosystem: "bundler") }
  let(:commit_message) { "commit-message" }
  let(:source_branch) { "dependabot-bundler-.-master-config-2.2.1" }
  let(:milestone_id) { 1 }
  let(:assignees) { [10] }
  let(:reviewers) { [11] }
  let(:approvers) { [12] }

  let(:mr_db) { create_mr(:build, "opened") }
  let(:mr) { Gitlab::ObjectifiedHash.new(id: mr_db.id, iid: mr_db.iid, web_url: "mr-url", created_at: Time.zone.now) }

  let(:updated_dependency) do
    Dependabot::UpdatedDependency.new(
      dependency: dependency,
      dependency_files: [instance_double(Dependabot::DependencyFile, directory: "/")],
      state: Dependabot::UpdatedDependency::HAS_UPDATES,
      updated_dependencies: updated_dependencies,
      updated_files: updated_files,
      vulnerable: false,
      auto_merge_rules: auto_merge_rules
    )
  end

  let(:mr_opt_keys) do
    %i[
      custom_labels
      branch_name_separator
      branch_name_prefix
      branch_name_max_length
    ]
  end

  let(:mr_params) do
    {
      assignees: assignees,
      reviewers: { reviewers: reviewers, approvers: approvers },
      milestone: milestone_id,
      label_language: true,
      commit_message_options: {},
      author_details: {},
      **config_entry.slice(*mr_opt_keys)
    }
  end

  let(:creator_args) do
    {
      source: fetcher.source,
      base_commit: fetcher.commit,
      dependencies: updated_dependencies,
      files: updated_files,
      credentials: credentials,
      github_redirection_service: "github.com",
      pr_message_footer: footer,
      provider_metadata: { target_project_id: nil },
      automerge_candidate: true,
      vulnerabilities_fixed: {},
      **mr_params
    }
  end

  let(:footer) do
    <<~MSG
      ---

      <details>
      <summary>Dependabot commands</summary>
      <br />
      You can trigger Dependabot actions by commenting on this MR

      - `#{AppConfig.commands_prefix} recreate` will recreate this MR rewriting all the manual changes and resolving conflicts

      </details>
    MSG
  end

  def create_mr(method, state, branch = source_branch)
    send(
      method,
      :merge_request,
      project: project,
      package_ecosystem: config_entry[:package_ecosystem],
      directory: config_entry[:directory],
      state: state,
      update_to: updated_dependency.current_versions,
      update_from: updated_dependency.previous_versions,
      branch: branch,
      target_branch: fetcher.source.branch,
      main_dependency: updated_dependency.name,
      auto_merge: updated_dependency.auto_mergeable?
    )
  end

  before do
    allow(Gitlab::UserFinder).to receive(:find).with(config_entry[:assignees]) { assignees }
    allow(Gitlab::UserFinder).to receive(:find).with(config_entry[:reviewers]) { reviewers }
    allow(Gitlab::UserFinder).to receive(:find).with(config_entry[:approvers]) { approvers }
    allow(Dependabot::PullRequestCreator).to receive(:new).with(**creator_args) { pr_creator }

    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(gitlab).to receive(:milestones)
      .with(project.name, title: config_entry[:milestone], include_parent_milestones: true)
      .and_return([Gitlab::ObjectifiedHash.new(id: milestone_id)])
  end

  context "without existing older mr", :aggregate_failures do
    let(:filtered_attributes) { %w[id created_at updated_at] }

    it "creates and persists merge request" do
      expect(creator_call).to eq(mr)

      expected_attributes = MergeRequest.find_by(project: project, id: mr.id)
                                        .attributes.except(*filtered_attributes)

      expect(expected_attributes).to eq(mr_db.attributes.except(*filtered_attributes))
    end
  end

  context "with existing older mr", :aggregate_failures do
    before do
      allow(Gitlab::BranchRemover).to receive(:call)
      allow(Gitlab::MergeRequest::Commenter).to receive(:call)
    end

    context "with service mode", :aggregate_failures do
      let(:superseded_mr) { create_mr(:build, "opened", "superseded-branch") }

      before do
        create_mr(:create, "closed")
        create_mr(:create, "opened", "test1")

        superseded_mr.save!
      end

      it "closes old merge request and removes branch" do
        expect(creator_call).to eq(mr)
        expect(superseded_mr.reload.state).to eq("closed")
        expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.branch)
        expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
          project.name,
          superseded_mr.iid,
          "This merge request has been superseded by !#{mr.iid}+"
        ).once
      end
    end

    context "with standalone mode", :standalone do
      let(:footer) { nil }
      let(:superseded_mr) do
        Gitlab::ObjectifiedHash.new(
          source_branch: "superseded-branch",
          title: "Bump #{updated_dependency.name} in #{config_entry[:directory]}",
          iid: Faker::Number.number(digits: 10),
          web_url: "superseded-mr-url"
        )
      end

      before do
        allow(gitlab).to receive(:merge_requests).with(
          project.name,
          state: "opened",
          scope: "created_by_me",
          in: "title",
          search: updated_dependency.name,
          created_before: mr.created_at
        ).and_return([superseded_mr])
      end

      it "close old merge request and removes branch" do
        expect(creator_call).to eq(mr)
        expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.source_branch)
        expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
          project.name,
          superseded_mr.iid,
          "This merge request has been superseded by !#{mr.iid}+"
        ).once
      end

      context "with grouped dependencies (comma-separated names in title)" do
        let(:superseded_mr) do
          Gitlab::ObjectifiedHash.new(
            source_branch: "superseded-branch",
            title: "Bump #{updated_dependency.name}, other-dep and another-dep in #{config_entry[:directory]}",
            iid: Faker::Number.number(digits: 10),
            web_url: "superseded-mr-url"
          )
        end

        it "closes old merge request with comma after dependency name" do
          expect(creator_call).to eq(mr)
          expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.source_branch)
        end
      end

      context "with security prefix in title" do
        let(:superseded_mr) do
          Gitlab::ObjectifiedHash.new(
            source_branch: "superseded-branch",
            title: "chore/security(deps): [security] bump #{updated_dependency.name}, " \
                   "other-dep in #{config_entry[:directory]}",
            iid: Faker::Number.number(digits: 10),
            web_url: "superseded-mr-url"
          )
        end

        it "closes old merge request with security prefix" do
          expect(creator_call).to eq(mr)
          expect(Gitlab::BranchRemover).to have_received(:call).with(project.name, superseded_mr.source_branch)
        end
      end

      context "when existing mr has similar but different dependency name" do
        let(:other_mr) do
          Gitlab::ObjectifiedHash.new(
            source_branch: "other-branch",
            title: "Bump #{updated_dependency.name}-extra from 1.0.0 to 2.0.0",
            iid: Faker::Number.number(digits: 10),
            web_url: "other-mr-url"
          )
        end

        before do
          allow(gitlab).to receive(:merge_requests).and_return([other_mr])
        end

        it "does not close unrelated merge request with similar name" do
          expect(creator_call).to eq(mr)
          expect(Gitlab::BranchRemover).not_to have_received(:call)
        end
      end
    end
  end

  context "with codeowners reviewers", :aggregate_failures do
    let(:resolved_user_ids) { [42, 43] }
    let(:resolved_group_ids) { [100] }
    let(:resolver_result) do
      Gitlab::Codeowners::Resolver::Result.new(users: resolved_user_ids, groups: resolved_group_ids)
    end

    before do
      allow(Gitlab::Codeowners::Resolver).to receive(:call)
        .with(updated_files: updated_dependency.updated_files)
        .and_return(resolver_result)
    end

    context "when reviewers is set to codeowners" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              schedule:
                interval: weekly
              assignees:
                - john_doe
              reviewers: codeowners
              approvers:
                - jane_smith
              milestone: "0.0.1"
        YAML
      end

      let(:mr_params) do
        {
          assignees: assignees,
          reviewers: { reviewers: resolved_user_ids, approvers: approvers },
          milestone: milestone_id,
          label_language: true,
          commit_message_options: {},
          author_details: {},
          **config_entry.slice(*mr_opt_keys)
        }
      end

      it "resolves reviewers from codeowners and keeps explicit approvers" do
        expect(creator_call).to eq(mr)
        expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(**mr_params))
      end
    end

    context "when approvers is set to codeowners" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              schedule:
                interval: weekly
              assignees:
                - john_doe
              reviewers:
                - john_smith
              approvers: codeowners
              milestone: "0.0.1"
        YAML
      end

      let(:mr_params) do
        {
          assignees: assignees,
          reviewers: { reviewers: reviewers, approvers: resolved_user_ids, group_approvers: resolved_group_ids },
          milestone: milestone_id,
          label_language: true,
          commit_message_options: {},
          author_details: {},
          **config_entry.slice(*mr_opt_keys)
        }
      end

      it "resolves approvers from codeowners and keeps explicit reviewers" do
        expect(creator_call).to eq(mr)
        expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(**mr_params))
      end
    end

    context "when both reviewers and approvers are set to codeowners" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              schedule:
                interval: weekly
              assignees:
                - john_doe
              reviewers: codeowners
              approvers: codeowners
              milestone: "0.0.1"
        YAML
      end

      let(:mr_params) do
        {
          assignees: assignees,
          reviewers: {
            reviewers: resolved_user_ids,
            approvers: resolved_user_ids,
            group_approvers: resolved_group_ids
          },
          milestone: milestone_id,
          label_language: true,
          commit_message_options: {},
          author_details: {},
          **config_entry.slice(*mr_opt_keys)
        }
      end

      it "resolves both from codeowners and merges group reviewers" do
        expect(creator_call).to eq(mr)
        expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(**mr_params))
      end
    end

    context "when codeowners resolution returns no groups" do
      let(:resolver_result) do
        Gitlab::Codeowners::Resolver::Result.new(users: resolved_user_ids, groups: nil)
      end

      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              schedule:
                interval: weekly
              assignees:
                - john_doe
              reviewers: codeowners
              approvers:
                - jane_smith
              milestone: "0.0.1"
        YAML
      end

      let(:mr_params) do
        {
          assignees: assignees,
          reviewers: { reviewers: resolved_user_ids, approvers: approvers },
          milestone: milestone_id,
          label_language: true,
          commit_message_options: {},
          author_details: {},
          **config_entry.slice(*mr_opt_keys)
        }
      end

      it "omits group_approvers from reviewers hash" do
        expect(creator_call).to eq(mr)
        expect(Dependabot::PullRequestCreator).to have_received(:new).with(hash_including(**mr_params))
      end
    end
  end
end
