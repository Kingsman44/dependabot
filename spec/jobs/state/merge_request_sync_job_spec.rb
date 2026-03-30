# frozen_string_literal: true

describe State::MergeRequestSyncJob, :integration, type: :job do
  subject(:job) { described_class }

  let(:project) { create(:project) }
  let(:gitlab_client) { instance_double(Gitlab::Client) }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab_client)
  end

  def run_sync(project_id = project.id, job_id = nil)
    job.perform_now(project_id, job_id)
  end

  it "queues job in high queue" do
    expect { job.perform_later(project.id) }.to have_enqueued_job(described_class).on_queue("high")
  end

  context "when project has no open merge requests" do
    before do
      allow(gitlab_client).to receive(:merge_request)
    end

    it "completes without calling gitlab" do
      run_sync

      expect(gitlab_client).not_to have_received(:merge_request)
    end
  end

  context "when scoped to a specific job" do
    let!(:target_mr) do
      create(:merge_request, project: project, state: "opened",
                             package_ecosystem: "bundler", directory: "/")
    end

    let!(:other_mr) do
      create(:merge_request, project: project, state: "opened",
                             package_ecosystem: "npm_and_yarn", directory: "/frontend")
    end

    let(:update_job) { project.update_jobs.first }

    before do
      allow(gitlab_client).to receive(:merge_request)
        .and_return(Gitlab::ObjectifiedHash.new("state" => "opened"))
    end

    it "only processes merge requests matching the job" do
      run_sync(project.id, update_job.id)

      expect(gitlab_client).to have_received(:merge_request).with(project.id, target_mr.iid)
      expect(gitlab_client).not_to have_received(:merge_request).with(project.id, other_mr.iid)
    end
  end

  context "with open merge requests" do
    let!(:mr) { create(:merge_request, project: project, state: "opened") }

    context "when gitlab mr is in sync" do
      before do
        allow(gitlab_client).to receive(:merge_request)
          .and_return(Gitlab::ObjectifiedHash.new("state" => "opened"))
      end

      it "keeps the merge request unchanged" do
        expect { run_sync }.not_to(change { mr.reload.state })
      end
    end

    context "when gitlab mr is not found" do
      let(:not_found_response) do
        Gitlab::ObjectifiedHash.new(
          code: 404,
          parsed_response: "Not found",
          request: { base_uri: "gitlab.com", path: "/merge_requests" }
        )
      end

      before do
        allow(gitlab_client).to receive(:merge_request)
          .and_raise(Gitlab::Error::NotFound.new(not_found_response))
      end

      it "destroys the local record" do
        run_sync

        expect(MergeRequest.exists?(mr.id)).to be(false)
      end
    end

    context "when gitlab mr is merged" do
      before do
        allow(gitlab_client).to receive(:merge_request)
          .and_return(Gitlab::ObjectifiedHash.new("state" => "merged"))
      end

      it "closes the local record" do
        run_sync

        expect(mr.reload.state).to eq("closed")
      end
    end

    context "when gitlab api returns an error" do
      before do
        allow(gitlab_client).to receive(:merge_request).and_raise(StandardError, "api error")
      end

      it "skips the merge request without raising" do
        expect { run_sync }.not_to(change { mr.reload.state })
      end
    end

    context "when mr is orphaned (no matching update job)" do
      let!(:orphaned_mr) do
        create(:merge_request, project: project, state: "opened",
                               package_ecosystem: "npm_and_yarn", directory: "/frontend")
      end

      before do
        allow(gitlab_client).to receive(:merge_request)
          .and_return(Gitlab::ObjectifiedHash.new("state" => "opened"))
        allow(Gitlab::BranchRemover).to receive(:call)
        allow(Gitlab::MergeRequest::Commenter).to receive(:call)
      end

      it "closes the orphaned mr and cleans up" do
        run_sync

        expect(orphaned_mr.reload.state).to eq("closed")
        expect(Gitlab::BranchRemover).to have_received(:call).with(project.id, orphaned_mr.branch)
        expect(Gitlab::MergeRequest::Commenter).to have_received(:call)
          .with(project.id, orphaned_mr.iid, a_string_including("no longer associated"))
      end

      it "does not close the non-orphaned mr" do
        expect { run_sync }.not_to(change { mr.reload.state })
      end
    end

    context "when project is forked" do
      let(:fork_id) { Faker::Number.number(digits: 7) }
      let(:project) { create(:project, forked_from_id: fork_id) }

      let!(:orphaned_mr) do
        create(:merge_request, project: project, state: "opened",
                               package_ecosystem: "npm_and_yarn", directory: "/frontend")
      end

      before do
        allow(gitlab_client).to receive(:merge_request)
          .and_return(Gitlab::ObjectifiedHash.new("state" => "opened"))
        allow(gitlab_client).to receive(:update_merge_request)
        allow(Gitlab::BranchRemover).to receive(:call)
        allow(Gitlab::MergeRequest::Commenter).to receive(:call)
      end

      it "closes the mr in the upstream fork project" do
        run_sync

        expect(gitlab_client).to have_received(:update_merge_request)
          .with(fork_id, orphaned_mr.iid, state_event: "close")
      end

      it "removes the branch from the configured project" do
        run_sync

        expect(Gitlab::BranchRemover).to have_received(:call).with(project.id, orphaned_mr.branch)
      end

      it "comments on the upstream fork project" do
        run_sync

        expect(Gitlab::MergeRequest::Commenter).to have_received(:call)
          .with(fork_id, orphaned_mr.iid, a_string_including("no longer associated"))
      end
    end
  end
end
