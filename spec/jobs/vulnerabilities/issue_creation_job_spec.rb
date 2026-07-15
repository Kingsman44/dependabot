# frozen_string_literal: true

describe Vulnerabilities::IssueCreationJob, :integration, type: :job do
  subject(:create_issues) { described_class.perform_now(run.id, error_details) }

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: weekly
          security-updates: true
          vulnerability-alerts:
            enabled: #{alerts_enabled}
            confidential: true
    YAML
  end

  let(:project) { create(:project, config_yaml: config_yaml, gitlab_access_token: "project-token") }
  let(:update_job) { project.update_jobs.first }
  let(:run) { create(:update_run, :running, job: update_job, security_updates_only: true) }
  let(:dependency_name) { Faker::Alphanumeric.unique.alpha(number: 12).downcase }
  let(:error_details) do
    {
      dependency_name: dependency_name,
      latest_resolvable_version: "0.20.0",
      lowest_non_vulnerable_version: "0.24.0"
    }
  end
  let(:gitlab) { instance_double(Gitlab::Client, create_issue: gitlab_issue) }
  let(:gitlab_issue) { Gitlab::ObjectifiedHash.new("iid" => 1, "web_url" => "https://gitlab/issues/1") }
  let(:template_contexts) { [] }
  let(:alerts_enabled) { true }

  let!(:vulnerability) do
    create(
      :vulnerability,
      package: dependency_name,
      vulnerable_version_range: ["< 0.24.0"],
      first_patched_version: ["0.24.0"]
    )
  end

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    allow(Gitlab::ClientWithRetry).to receive(:client_access_token=)
    allow(Gitlab::LabelCreator).to receive(:call)
    allow(Gitlab::UserFinder).to receive(:find).and_return(nil)
    allow(Gitlab::Vulnerabilities::IssueTemplate).to receive(:call) do |_vulnerability, context|
      template_contexts << context
      "issue body"
    end
  end

  it "passes failed security update context to issue creation" do
    create_issues

    expect(template_contexts.first).to have_attributes(
      directory: "/",
      dependency_name: dependency_name,
      latest_resolvable_version: "0.20.0",
      lowest_non_vulnerable_version: "0.24.0"
    )
  end

  it "associates the vulnerability issue with the update job" do
    create_issues

    expect(project.vulnerability_issues.pluck(:update_job_id)).to contain_exactly(update_job.id)
  end

  it "initializes project GitLab token" do
    create_issues

    expect(Gitlab::ClientWithRetry).to have_received(:client_access_token=).with("project-token")
  end

  context "with multiple vulnerabilities affecting the failed dependency" do
    let!(:second_vulnerability) do
      create(:vulnerability, package: dependency_name, vulnerable_version_range: ["< 0.25.0"])
    end

    it "creates one issue per vulnerability" do
      create_issues

      expect(project.vulnerability_issues.pluck(:vulnerability_id)).to contain_exactly(
        vulnerability.id,
        second_vulnerability.id
      )
    end
  end

  context "with multiple configured directories and no failed directory" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directories:
              - /api
              - /web
            schedule:
              interval: weekly
            security-updates: true
            vulnerability-alerts:
              enabled: true
      YAML
    end

    it "creates an issue without directory context" do
      create_issues

      expect(project.vulnerability_issues.pluck(:update_job_id)).to contain_exactly(update_job.id)
      expect(template_contexts.first.directory).to be_nil
    end
  end

  context "with a single glob directory" do
    let(:config_yaml) do
      <<~YAML
        version: 2
        updates:
          - package-ecosystem: bundler
            directory: "/services/*"
            schedule:
              interval: weekly
            security-updates: true
            vulnerability-alerts:
              enabled: true
      YAML
    end

    it "omits directory context" do
      create_issues

      expect(template_contexts.first.directory).to be_nil
    end
  end

  context "with vulnerability alerts disabled" do
    let(:alerts_enabled) { false }

    it "skips issue creation" do
      create_issues

      expect(gitlab).not_to have_received(:create_issue)
    end
  end
end
