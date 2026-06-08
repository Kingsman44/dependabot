# frozen_string_literal: true

require "dependabot/updater/builder_context/service_context"

describe Dependabot::Updater::BuilderContext::ServiceContext, :integration do
  subject(:context) { described_class.new(run_id: run.id) }

  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: main
          schedule:
            interval: weekly
    YAML
  end

  let(:project) { create(:project, config_yaml: config_yaml) }
  let(:update_job) { create(:update_job, project: project, name: "main", package_ecosystem: "bundler", directory: "/") }
  let(:vulnerability) { build(:vulnerability, package: "rails") }

  let(:run) do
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

  before do
    allow(Github::Vulnerabilities::LocalStore).to receive(:call).with("bundler").and_return([vulnerability])

    create(:merge_request, project: project, job: update_job, main_dependency: "rails")
    create(:merge_request, project: project, job: update_job, dependency_group_name: "production")
  end

  it "exposes persisted run context", :aggregate_failures do
    expect(context.project).to eq(project)
    expect(context.update_job).to eq(update_job)
    expect(context.dependency_names).to eq(%w[rails rack])
    expect(context.dependency_group_to_refresh).to eq("production")
    expect(context.ignore_rules?).to be(true)
  end

  it "exposes config and supporting collections", :aggregate_failures do
    expect(context.config_entry).to include(package_ecosystem: "bundler", directory: "/", name: "main")
    expect(context.credentials).to all(be_a(Dependabot::Credential))
    expect(context.security_updates_only?).to be(true)
    expect(context.security_advisories).to eq([vulnerability])
    expect(context.existing_pull_requests.first.main_dependency).to eq("rails")
    expect(context.existing_group_pull_requests.first.dependency_group_name).to eq("production")
  end
end
