# frozen_string_literal: true

require "dependabot/updater/builder_context"

describe Dependabot::Updater::BuilderContext, :integration do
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

  before do
    allow(Github::Vulnerabilities::LocalStore).to receive(:call).with("bundler").and_return([vulnerability])
  end

  describe "ServiceContext" do
    subject(:context) { Dependabot::Updater::BuilderContext::ServiceContext.new(run_id: run.id) }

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

  describe "StandaloneContext" do
    subject(:context) do
      Dependabot::Updater::BuilderContext::StandaloneContext.new(
        project_name: project.name,
        package_ecosystem: "bundler",
        directory: "/",
        config_name: "main"
      )
    end

    before do
      allow(Dependabot::Config::Fetcher).to receive(:call).with(project.name).and_return(project.configuration)
    end

    it "exposes fetched project context", :aggregate_failures do
      expect(context.project.name).to eq(project.name)
      expect(context.update_job.package_ecosystem).to eq("bundler")
      expect(context.config_entry).to include(package_ecosystem: "bundler", directory: "/", name: "main")
      expect(context.security_updates_only?).to be(false)
    end

    it "uses empty refresh and merge request state", :aggregate_failures do
      expect(context.dependency_names).to eq([])
      expect(context.dependency_group_to_refresh).to be_nil
      expect(context.ignore_rules?).to be(false)
      expect(context.existing_pull_requests).to eq([])
      expect(context.existing_group_pull_requests).to eq([])
    end
  end

  describe ".from_env" do
    it "uses service context when DEPENDABOT_JOB_ID is present" do
      run = create(:update_run, job: update_job)

      with_env("DEPENDABOT_JOB_ID" => run.id.to_s) do
        expect(described_class.from_env).to be_a(Dependabot::Updater::BuilderContext::ServiceContext)
      end
    end

    context "with standalone builder environment" do
      let(:project_name) { "group/project" }
      let(:package_ecosystem) { "bundler" }
      let(:directory) { "/" }
      let(:config_name) { "bundler" }

      around do |example|
        with_env(
          "DEPENDABOT_JOB_ID" => "1",
          "STANDALONE_PROJECT_NAME" => project_name,
          "STANDALONE_PACKAGE_ECOSYSTEM" => package_ecosystem,
          "STANDALONE_DIRECTORY" => directory,
          "STANDALONE_CONFIG_NAME" => config_name
        ) { example.run }
      end

      it "returns a standalone context" do
        context = described_class.from_env

        expect(context).to be_a(described_class::StandaloneContext)
      end
    end
  end
end
