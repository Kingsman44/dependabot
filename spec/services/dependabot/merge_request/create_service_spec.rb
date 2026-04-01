# frozen_string_literal: true

describe Dependabot::MergeRequest::CreateService, :integration do
  include_context "with dependabot helper"

  let(:pr_updater) { instance_double(Dependabot::PullRequestUpdater, update: nil) }

  let(:gitlab) do
    instance_double(
      Gitlab::Client,
      rebase_merge_request: nil,
      accept_merge_request: nil,
      merge_request_approval_state: nil,
      user: nil
    )
  end

  let(:mr_creator) do
    instance_double(
      Gitlab::MergeRequest::Creator,
      branch_name: source_branch,
      commit_message: commit_message,
      call: create_mr_return
    )
  end

  let(:fetcher) do
    instance_double(
      Dependabot::MultiDirFileFetcher,
      files: [dependency_files],
      commit: "commit",
      source: Dependabot::Source.new(
        provider: "gitlab",
        hostname: URI(AppConfig.gitlab_url).host,
        api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
        repo: project.name,
        directory: "/",
        branch: "master"
      )
    )
  end

  let(:config_yaml) do
    {
      "version" => 2,
      "updates" => [{
        "package-ecosystem" => "bundler",
        "directory" => "/",
        "schedule" => {
          "interval" => "weekly"
        },
        "auto-merge" => auto_merge,
        "auto-approve" => auto_approve,
        "unsubscribe-from-mr" => unsubscribe
      }]
    }.to_yaml
  end

  let(:project) { create(:project, forked_from_id: target_project_id, config_yaml: config_yaml) }
  let(:source_branch) { "dependabot-bundler-.-master-config-2.2.1" }
  let(:target_branch) { "master" }
  let(:config_entry) { project.configuration.entry(package_ecosystem: "bundler") }
  let(:has_conflicts) { true }
  let(:head_pipeline) { nil }
  let(:target_project_id) { nil }
  let(:commit_message) { "update-commit" }
  let(:conflicts) { false }
  let(:credentials) { Credentials.call(nil) }
  let(:auto_merge) { true }
  let(:unsubscribe) { false }
  let(:auto_approve) { false }

  let(:existing_mr) { mr }
  let(:closed_mr) { nil }
  let(:create_mr_return) { mr }

  let(:mr) do
    Gitlab::ObjectifiedHash.new(
      "web_url" => "mr-url",
      "id" => Faker::Number.unique.number(digits: 10),
      "iid" => Faker::Number.unique.number(digits: 10),
      "sha" => "5f92cc4d9939",
      "has_conflicts" => has_conflicts,
      "head_pipeline" => head_pipeline,
      "references" => { "short" => "!1" },
      "project_id" => 1
    )
  end

  let(:updated_dependency) do
    Dependabot::UpdatedDependency.new(
      dependency: dependency,
      dependency_files: [instance_double(Dependabot::DependencyFile)],
      state: Dependabot::UpdatedDependency::HAS_UPDATES,
      updated_dependencies: updated_dependencies,
      updated_files: updated_files,
      vulnerable: false,
      auto_merge_rules: config_entry[:auto_merge]
    )
  end

  let(:creator_args) do
    {
      project: project,
      fetcher: fetcher,
      updated_dependency: updated_dependency,
      config_entry: config_entry,
      credentials: credentials,
      target_project_id: target_project_id
    }
  end

  let(:updater_args) do
    {
      credentials: credentials,
      source: fetcher.source,
      base_commit: fetcher.commit,
      old_commit: commit_message,
      pull_request_number: mr.iid,
      files: updated_dependency.updated_files,
      provider_metadata: { target_project_id: target_project_id }
    }
  end

  def create_mr(recreate: false)
    described_class.call(
      project: project,
      fetcher: fetcher,
      config_entry: config_entry,
      recreate: recreate,
      updated_dependency: updated_dependency,
      credentials: credentials
    )
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(Gitlab::MergeRequestFinder).to receive(:find).with(
      project: project.name,
      source_branch: source_branch,
      target_branch: fetcher.source.branch,
      state: "opened"
    ).and_return(existing_mr)
    allow(Gitlab::MergeRequestFinder).to receive(:find).with(
      project: project.name,
      source_branch: source_branch,
      target_branch: fetcher.source.branch,
      state: "closed"
    ).and_return(closed_mr)

    allow(Gitlab::MergeRequest::Creator).to receive(:new).with(**creator_args) { mr_creator }
    allow(Dependabot::PullRequestUpdater).to receive(:new).with(**updater_args) { pr_updater }
    allow(Gitlab::MergeRequest::Commenter).to receive(:call)
  end

  describe "standalone", :aggregate_failures, :standalone do
    let(:existing_mr) { nil }

    context "with auto-merge" do
      context "with merge train" do
        let(:auto_merge) { { "merge-train" => true } }

        before do
          allow(gitlab).to receive(:add_merge_request_to_merge_train)
        end

        it "creates merge request and adds to merge train" do
          create_mr

          expect(gitlab).to have_received(:add_merge_request_to_merge_train).with(
            mr.project_id,
            mr.iid,
            when_pipeline_succeeds: true,
            squash: false
          )
        end
      end

      context "without merge train" do
        it "creates merge request and sets to be merged automatically" do
          expect(create_mr).to eq(mr)
          expect(mr_creator).to have_received(:call)
          expect(gitlab).to have_received(:accept_merge_request).with(
            mr.project_id,
            mr.iid,
            merge_when_pipeline_succeeds: true,
            squash: false
          )
        end
      end
    end

    context "without auto-merge" do
      let(:auto_merge) { false }

      it "creates merge request and doesn't set to be merged automatically" do
        expect(create_mr).to eq(mr)
        expect(mr_creator).to have_received(:call)
        expect(gitlab).not_to have_received(:accept_merge_request)
      end
    end

    context "with unsubscribe_from_mr set to true" do
      let(:unsubscribe) { true }

      before do
        allow(gitlab).to receive(:unsubscribe_from_merge_request)
      end

      it "unsubscribes from merge request" do
        expect(create_mr).to eq(mr)
        expect(gitlab).to have_received(:unsubscribe_from_merge_request).with(mr.project_id, mr.iid)
      end
    end
  end

  describe "non standalone", :aggregate_failures do
    context "with new merge request" do
      context "with auto-approve" do
        let(:auto_approve) { true }

        before do
          allow(gitlab).to receive(:approve_merge_request)
        end

        context "with created merge request" do
          let(:existing_mr) { nil }

          it "automatically approves created merge request" do
            create_mr

            expect(gitlab).to have_received(:approve_merge_request).with(mr.project_id, mr.iid)
          end
        end

        context "with updated merge request" do
          let(:create_mr_return) { nil }

          before do
            allow(gitlab).to receive_messages(
              user: Gitlab::ObjectifiedHash.new({ "username" => "test" }),
              merge_request_approval_state: Gitlab::ObjectifiedHash.new({
                "rules" => [{ "approved_by" => [{ "username" => "test" }] }]
              })
            )
          end

          it "skips already approved merge request" do
            create_mr

            expect(gitlab).to have_received(:user)
            expect(gitlab).to have_received(:merge_request_approval_state)
            expect(gitlab).not_to have_received(:approve_merge_request)
          end
        end
      end

      context "without fork" do
        it "gets created in same project" do
          expect(create_mr).to eq(mr)
          expect(mr_creator).to have_received(:call)
          expect(gitlab).not_to have_received(:accept_merge_request)
        end
      end

      context "with fork" do
        let(:target_project_id) { 1 }

        before do
          config_entry[:fork] = true

          allow(Gitlab::MergeRequestFinder).to receive(:find).with(
            project: target_project_id,
            source_branch: source_branch,
            target_branch: fetcher.source.branch,
            state: "closed"
          ).and_return(closed_mr)
          allow(Gitlab::MergeRequestFinder).to receive(:find).with(
            project: target_project_id,
            source_branch: source_branch,
            target_branch: fetcher.source.branch,
            state: "opened"
          ).and_return(existing_mr)
        end

        it "gets created in forked project" do
          expect(create_mr).to eq(mr)
          expect(mr_creator).to have_received(:call)
          expect(gitlab).not_to have_received(:accept_merge_request)
        end
      end
    end

    context "with existing merge request" do
      let(:create_mr_return) { nil }

      it "gets updated" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "with existing closed merge request" do
      let(:closed_mr) { mr }

      it "skips mr creation" do
        expect(create_mr).to be_nil
        expect(mr_creator).not_to have_received(:call)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).not_to have_received(:accept_merge_request)
      end
    end

    context "with update run association" do
      let(:run) { create(:update_run) }
      let(:persisted_mr) { create(:merge_request, id: mr.id, iid: mr.iid, project: project) }

      before do
        persisted_mr
        RequestStore[:update_run_id] = run.id
      end

      after do
        RequestStore[:update_run_id] = nil
      end

      context "when merge request is created" do
        let(:existing_mr) { nil }

        it "associates the merge request with the update run" do
          create_mr

          expect(run.reload.merge_requests).to include(persisted_mr)
        end

        it "sets the job on the merge request" do
          create_mr

          expect(persisted_mr.reload.job).to eq(run.job)
        end
      end

      context "when merge request is rebased" do
        let(:create_mr_return) { nil }
        let(:has_conflicts) { false }

        before do
          config_entry[:rebase_strategy][:strategy] = "all"
        end

        it "associates the merge request with the update run" do
          create_mr

          expect(run.reload.merge_requests).to include(persisted_mr)
        end
      end

      context "when merge request is recreated" do
        let(:create_mr_return) { nil }
        let(:has_conflicts) { true }

        it "associates the merge request with the update run" do
          create_mr

          expect(run.reload.merge_requests).to include(persisted_mr)
        end
      end

      context "without update run id in RequestStore" do
        before do
          RequestStore[:update_run_id] = nil
        end

        it "does not attempt association" do
          expect(create_mr).to eq(mr)
        end
      end

      context "when merge request record does not exist" do
        before do
          persisted_mr.destroy!
        end

        it "does not raise an error" do
          expect { create_mr }.not_to raise_error
        end
      end
    end

    context "without conflicts and rebase strategy - none" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }

      before do
        config_entry[:rebase_strategy][:strategy] = "none"
      end

      it "skips updating" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
      end

      it "updates on recreate flag" do
        expect(create_mr(recreate: true)).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "without conflicts and rebase strategy - auto" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }

      before do
        config_entry[:rebase_strategy][:strategy] = "auto"
      end

      it "skips updating" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).not_to have_received(:rebase_merge_request)
      end

      it "updates on recreate flag" do
        expect(create_mr(recreate: true)).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "without conflicts and rebase strategy - all" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }

      before do
        config_entry[:rebase_strategy][:strategy] = "all"
      end

      it "triggers merge request rebase" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).to have_received(:rebase_merge_request)
      end
    end

    context "with conflicts and rebase strategy - none" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { true }

      before do
        config_entry[:rebase_strategy][:strategy] = "none"
      end

      it "skips updating" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
      end

      it "recreates on recreate flag" do
        expect(create_mr(recreate: true)).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "with conflicts and rebase strategy - auto" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { true }

      before do
        config_entry[:rebase_strategy][:strategy] = "auto"
      end

      it "recreates on conflict" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end

      it "recreates on recreate flag" do
        expect(create_mr(recreate: true)).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "with conflicts and rebase strategy - all" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { true }

      before do
        config_entry[:rebase_strategy][:strategy] = "all"
      end

      it "recreates on conflict" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "without conflicts, rebase strategy auto, on-failed-pipeline enabled and pipeline failed" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }
      let(:head_pipeline) { { "status" => "failed" } }

      before do
        config_entry[:rebase_strategy][:on_failed_pipeline] = true
      end

      it "triggers merge request rebase" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).to have_received(:rebase_merge_request)
      end
    end

    context "without conflicts, rebase strategy auto, on-failed-pipeline enabled and pipeline succeeded" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }
      let(:head_pipeline) { { "status" => "success" } }

      before do
        config_entry[:rebase_strategy][:on_failed_pipeline] = true
      end

      it "skips updating" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).not_to have_received(:rebase_merge_request)
      end
    end

    context "with conflicts, on-failed-pipeline enabled and pipeline failed" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { true }
      let(:head_pipeline) { { "status" => "failed" } }

      before do
        config_entry[:rebase_strategy][:on_failed_pipeline] = true
      end

      it "recreates on conflict" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).to have_received(:update)
      end
    end

    context "without conflicts, on-failed-pipeline disabled and pipeline failed" do
      let(:create_mr_return) { nil }
      let(:has_conflicts) { false }
      let(:head_pipeline) { { "status" => "failed" } }

      it "skips updating" do
        expect(create_mr).to eq(mr)
        expect(pr_updater).not_to have_received(:update)
        expect(gitlab).not_to have_received(:rebase_merge_request)
      end
    end

    context "with gitlab error on creation" do
      let(:response_mock) do
        Gitlab::ObjectifiedHash.new(
          code: 500,
          parsed_response: "Failure",
          request: { base_uri: "gitlab.com", path: "/merge_request" }
        )
      end

      before do
        allow(mr_creator).to receive(:call).and_raise(gitlab_error)
      end

      context "with conflict error" do
        let(:gitlab_error) { Gitlab::Error::Conflict.new(response_mock) }

        it "rescues error and performs mr update" do
          expect(create_mr).to eq(mr)
          expect(pr_updater).to have_received(:update)
        end
      end

      context "with gitlab error and created mr" do
        let(:gitlab_error) { Gitlab::Error::NotFound.new(response_mock) }

        it "rescues error and returns mr" do
          expect(create_mr).to eq(mr)
          expect(pr_updater).not_to have_received(:update)
        end
      end

      context "with gitlab error and not created mr" do
        let(:gitlab_error) { Gitlab::Error::ServiceUnavailable.new(response_mock) }

        before do
          allow(Gitlab::MergeRequestFinder).to receive(:find).and_return(nil)
        end

        it "raises initial error" do
          expect { create_mr }.to raise_error(Gitlab::Error::ServiceUnavailable)
        end
      end
    end
  end
end
