# frozen_string_literal: true

describe Webhooks::MergeRequestEventHandler, :integration do
  let(:gitlab) do
    instance_double(Gitlab::Client, create_branch: "response", accept_merge_request: nil, rebase_merge_request: nil)
  end

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
          rebase-strategy:
            strategy: #{rebase_strategy}
            on-approval: #{rebase_on_approval}
    YAML
  end

  let(:project) do
    create(
      :project_with_mr,
      config_yaml: config_yaml,
      state: "opened",
      auto_merge: false,
      update_from: "test-0.1",
      branch: "dep-update"
    )
  end

  let(:merge_request) { project.merge_requests.find_by!(state: "opened", branch: "dep-update") }
  let(:mr_iid) { merge_request.iid }
  let(:config_entry) { project.configuration.entry(package_ecosystem: "bundler") }
  let(:args) { { project_name: project.name, mr_iid: mr_iid, action: action, merge_status: "can_be_merged" } }
  let(:rebase_strategy) { "auto" }
  let(:rebase_on_approval) { false }

  let(:open_merge_request) do
    build(
      :merge_request,
      project: project,
      changed_directories: ["/web"],
      package_ecosystem: config_entry[:package_ecosystem],
      state: "opened",
      auto_merge: false,
      update_from: "test-0.1"
    )
  end

  let(:other_open_merge_request) do
    build(
      :merge_request,
      project: project,
      changed_directories: ["/docs"],
      package_ecosystem: config_entry[:package_ecosystem],
      state: "opened",
      auto_merge: false,
      update_from: "test-0.1"
    )
  end

  let(:closed_merge_request) do
    build(
      :merge_request,
      project: project,
      changed_directories: ["/"],
      package_ecosystem: config_entry[:package_ecosystem],
      state: "closed",
      auto_merge: false,
      update_from: "test-0.1",
      branch: "mr-branch",
      target_branch: "master"
    )
  end

  let(:close_comment) do
    <<~TXT
      Dependabot won't notify anymore about this release, but will get in touch when a new version is available. \
      You can also ignore all major, minor, or patch releases for a dependency by adding an [`ignore` condition](https://docs.github.com/en/code-security/supply-chain-security/configuration-options-for-dependency-updates#ignore) with the desired `update_types` to your config file.
    TXT
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current) { gitlab }
    allow(Mr::UpdateJob).to receive(:perform_later)
    allow(Mr::RecreateJob).to receive(:perform_later)
  end

  context "with mr reopen action", :aggregate_failures do
    let(:mr) { closed_merge_request }
    let(:mr_iid) { closed_merge_request.iid }
    let(:action) { "reopen" }

    before do
      allow(gitlab).to receive(:branch).with(project.name, mr.branch).and_raise(
        Gitlab::Error::NotFound.new(
          Gitlab::ObjectifiedHash.new(
            code: 404,
            parsed_response: "Failure",
            request: { base_uri: "gitlab.com", path: "/branch" }
          )
        )
      )

      closed_merge_request.save!
    end

    it "reopens closed mr and triggers update" do
      result = described_class.call(**args)

      expect(result).to eq({ reopened_merge_request: true })
      expect(closed_merge_request.reload.state).to eq("opened")
      expect(gitlab).to have_received(:create_branch).with(project.name, mr.branch, mr.target_branch)
      expect(Mr::RecreateJob).to have_received(:perform_later).with(
        project.name,
        mr_iid
      )
    end
  end

  context "with mr close action", :aggregate_failures do
    let(:action) { "close" }

    before do
      allow(Gitlab::MergeRequest::Commenter).to receive(:call)
      allow(Gitlab::BranchRemover).to receive(:call)
    end

    it "closes saved mr, removes branch and adds a comment" do
      result = described_class.call(**args)

      expect(result).to eq({ closed_merge_request: true })
      expect(merge_request.reload.state).to eq("closed")
      expect(Gitlab::BranchRemover).to have_received(:call).with(
        project.name, merge_request.branch
      )
      expect(Gitlab::MergeRequest::Commenter).to have_received(:call).with(
        project.name, merge_request.iid, close_comment
      )
    end

    it "skips non existing mrs" do
      expect(described_class.call(**args, mr_iid: 2)).to eq(
        { message: "Not dependency update merge request", skipped: true }
      )
    end
  end

  context "with mr merge action", :aggregate_failures do
    let(:action) { "merge" }

    before do
      update_job = project.update_jobs.first
      merge_request.update!(job: update_job, changed_directories: ["/api", "/web"])
      open_merge_request.update!(job: update_job)
      other_open_merge_request.update!(job: update_job)
    end

    context "with auto-rebase enabled" do
      it "updates only open merge requests with overlapping changed scope", :aggregate_failures do
        described_class.call(**args)

        expect(merge_request.reload.state).to eq("merged")
        expect(Mr::UpdateJob).to have_received(:perform_later).with(
          project.name, open_merge_request.iid, ecosystem_update: true
        )
        expect(Mr::UpdateJob).not_to have_received(:perform_later).with(
          project.name, other_open_merge_request.iid, ecosystem_update: true
        )
      end
    end

    context "with auto-rebase disabled" do
      let(:rebase_strategy) { "none" }

      it "skips update for auto-rebase: none option" do
        described_class.call(**args)

        expect(Mr::UpdateJob).not_to have_received(:perform_later)
      end
    end
  end

  context "with mr approved action" do
    let(:action) { "approved" }
    let(:rebase_strategy) { "auto" }
    let(:rebase_on_approval) { true }

    it "rebases merge request" do
      described_class.call(**args)

      expect(gitlab).to have_received(:rebase_merge_request).with(project.name, merge_request.iid)
    end

    context "without project configuration" do
      before { project.configuration.destroy! }

      it "raises the missing configuration error" do
        expect { described_class.call(**args) }.to raise_error(Webhooks::HookHandler::MissingConfigError)
      end
    end

    context "with an associated job" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directory: "/"
              name: fallback
              schedule:
                interval: weekly
              rebase-strategy:
                strategy: auto
                on-approval: true
            - package-ecosystem: bundler
              directory: "/"
              name: job-config
              schedule:
                interval: weekly
              rebase-strategy:
                strategy: auto
                on-approval: false
        YAML
      end

      before do
        update_job = project.update_jobs.last
        update_job.update!(name: "job-config")
        merge_request.update!(job: update_job, config_name: "job-config")
      end

      it "uses the associated job entry" do
        described_class.call(**args)

        expect(gitlab).not_to have_received(:rebase_merge_request)
      end
    end
  end
end
