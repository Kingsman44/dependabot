# frozen_string_literal: true

describe Dependabot::Job::Context, :integration do
  subject(:context) { described_class.new(run_id: run.id) }

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directories:
            - /api
            - /web
          name: main
          schedule:
            interval: weekly
    YAML
  end

  let(:update_job) do
    create(:update_job, project: project, name: "main", package_ecosystem: "bundler",
                        directories: ["/api", "/web"])
  end
  let(:project) { create(:project, config_yaml: config_yaml) }

  let!(:run) do
    create(
      :update_run,
      :running,
      job: update_job,
      dependency_names: %w[rails rack],
      dependency_group_to_refresh: "production",
      ignore_rules: true,
      security_updates_only: true
    )
  end

  let!(:vulnerability) { create(:vulnerability, package: "rails") }

  before do
    create(:merge_request, project: project, job: update_job, main_dependency: "rails")
    create(:merge_request, project: project, job: update_job, dependency_group_name: "production")
  end

  it "exposes persisted run context", :aggregate_failures do
    expect(context.project).to eq(project)
    expect(context.update_job).to eq(update_job)
    expect(context.dependency_names).to eq(%w[rails rack])
    expect(context.dependency_group_to_refresh).to eq("production")
    expect(context.ignore_rules?).to be(true)
    expect(context.directories).to eq(["/api", "/web"])
  end

  it "exposes config and supporting collections", :aggregate_failures do
    expect(context.config_entry).to include(
      package_ecosystem: "bundler", directories: ["/api", "/web"], name: "main"
    )
    expect(context.credentials).to all(be_a(Dependabot::Credential))
    expect(context.security_updates_only?).to be(true)
    expect(context.security_vulnerabilities).to include(vulnerability)
    expect(context.existing_pull_requests.first.main_dependency).to eq("rails")
    expect(context.existing_group_pull_requests.first.dependency_group_name).to eq("production")
  end
end
