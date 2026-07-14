# frozen_string_literal: true

describe Dependabot::Job::Creator, :integration do
  subject(:create_job) { described_class.call }

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: /
          open-pull-requests-limit: #{open_mr_limit}
          open-security-pull-requests-limit: 10
          schedule:
            interval: weekly

    YAML
  end

  let(:project) { create(:project, config_yaml: config_yaml) }
  let(:update_job) { project.update_jobs.first }
  let(:run) do
    create(
      :update_run,
      :running,
      job: update_job,
      name: run_name,
      security_updates_only: run_name == Update::Run::SECURITY_UPDATE
    )
  end

  let(:context) { instance_double(Dependabot::Job::Context, run: run, config_entry: project.configuration.updates.first, project: project) }

  let(:directory) { Dir.mktmpdir("job-json") }
  let(:job_path) { File.join(directory, "job.json").to_s }
  let(:token_path) { File.join(directory, "job-token").to_s }
  let(:encrypted_token) { EncryptHelper.encrypt_deterministic("job-token") }
  let(:run_name) { Update::Run::VERSION_UPDATE }
  let(:security_updates_only) { false }
  let(:repo_contents_path) { "/tmp/dependabot/repo-contents" }
  let(:open_mr_limit) { 5 }
  let(:open_mr_count) { 3 }

  let(:env) do
    {
      "DEPENDABOT_API_URL" => "http://localhost:3000/api/internal",
      "DEPENDABOT_JOB_ID" => run.id.to_s,
      "DEPENDABOT_JOB_PATH" => job_path,
      "DEPENDABOT_JOB_TOKEN_FILE" => token_path,
      "DEPENDABOT_REPO_CONTENTS_PATH" => repo_contents_path,
      "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => encrypted_token
    }
  end

  before do
    allow(Dependabot::Job::Context).to receive(:new).with(run_id: run.id).and_return(context)
    allow(Dependabot::Job::JsonBuilder).to receive(:call).and_return({ "job" => { "id" => run.id.to_s } })

    create(:merge_request, state: "closed", project: project, job: update_job)
    create_list(
      :merge_request,
      open_mr_count,
      project: project,
      job: update_job,
      security_update: run_name == Update::Run::SECURITY_UPDATE
    )
  end

  after do
    FileUtils.rm_rf(directory)
  end

  around do |example|
    with_env(env) { example.run }
  end

  it "writes job json and decrypted token", :aggregate_failures do
    create_job

    expect(File.read(token_path)).to eq("job-token")
    expect(JSON.parse(File.read(job_path))).to eq("job" => { "id" => run.id.to_s })
    expect(Dependabot::Job::JsonBuilder).to have_received(:call).with(
      context: context,
      repo_contents_path: repo_contents_path
    )
    expect(run.merge_request_budget).to eq(2)
  end

  context "with security updates only" do
    let(:run_name) { Update::Run::SECURITY_UPDATE }

    it "uses the security merge request limit" do
      create_job

      expect(run.merge_request_budget).to eq(7)
    end
  end

  context "with unlimited merge request budget" do
    let(:open_mr_limit) { -1 }

    it "leaves the default unlimited budget unchanged" do
      create_job

      expect(run.merge_request_budget).to eq(-1)
    end
  end

  context "when updating an existing pull request" do
    let(:run_name) { Update::Run::MERGE_REQUEST_UPDATE }

    it "leaves the default unlimited budget unchanged" do
      create_job

      expect(run.merge_request_budget).to eq(-1)
    end
  end

  context "when job JSON creation fails" do
    let(:error) { RuntimeError.new("json failure") }

    before do
      allow(Dependabot::Job::JsonBuilder).to receive(:call).and_raise(error)
      allow(Sentry).to receive(:capture_exception)
    end

    it "reports and re-raises an unexpected error", :aggregate_failures do
      expect { create_job }.to raise_error(RuntimeError, "json failure")
      expect(Sentry).to have_received(:capture_exception).with(error)
    end

    context "with no applicable vulnerability" do
      let(:error) do
        Dependabot::Job::SkipJobError.new("No applicable vulnerabilities found, skipping job")
      end

      it "re-raises without error reporting", :aggregate_failures do
        expect { create_job }.to raise_error(Dependabot::Job::SkipJobError)
        expect(Sentry).not_to have_received(:capture_exception)
      end
    end
  end

  context "with standalone mode", :standalone do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directories:
              - /api
              - /web
            open-pull-requests-limit: #{open_mr_limit}
            open-security-pull-requests-limit: 10
            schedule:
              interval: weekly
      YAML
    end
    let(:gitlab) { instance_double(Gitlab::Client, merge_requests: gitlab_merge_requests) }

    let(:gitlab_merge_requests) do
      [
        Gitlab::ObjectifiedHash.new(title: "Bump rails from 7.0.0 to 7.1.0 in /api", labels: %w[dependencies ruby]),
        Gitlab::ObjectifiedHash.new(title: "Bump rack from 2.0.0 to 2.2.0 in /web", labels: %w[dependencies ruby]),
        Gitlab::ObjectifiedHash.new(title: "Manual dependency update", labels: %w[dependencies ruby])
      ]
    end

    before do
      allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    end

    it "calculates correct remaining merge request budget", :aggregate_failures do
      create_job

      expect(gitlab).to have_received(:merge_requests).with(
        project.name,
        state: "opened",
        scope: "created_by_me",
        in: "title",
        search: "Bump",
        labels: "ruby",
        not: { labels: "security" }
      )
      expect(run.merge_request_budget).to eq(3)
    end

    context "with security updates only" do
      let(:run_name) { Update::Run::SECURITY_UPDATE }
      let(:gitlab_merge_requests) do
        [
          Gitlab::ObjectifiedHash.new(title: "Bump rack from 2.0.0 to 2.2.6 in /api", labels: %w[security ruby]),
          Gitlab::ObjectifiedHash.new(title: "Manual dependency update", labels: %w[security ruby])
        ]
      end

      it "calculates correct remaining merge request budget", :aggregate_failures do
        create_job

        expect(gitlab).to have_received(:merge_requests).with(
          project.name,
          state: "opened",
          scope: "created_by_me",
          in: "title",
          search: "Bump",
          labels: "ruby,security"
        )
        expect(run.merge_request_budget).to eq(9)
      end
    end

    context "with a globbed configured scope" do
      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              directories:
                - /apps/*
              open-pull-requests-limit: #{open_mr_limit}
              schedule:
                interval: weekly
        YAML
      end
      let(:gitlab_merge_requests) do
        [
          Gitlab::ObjectifiedHash.new(title: "Bump rails from 7.0.0 to 7.1.0 in /apps/api"),
          Gitlab::ObjectifiedHash.new(title: "Manual dependency update")
        ]
      end

      it "counts merge requests in a concrete matched directory" do
        create_job

        expect(run.merge_request_budget).to eq(4)
      end
    end
  end
end
