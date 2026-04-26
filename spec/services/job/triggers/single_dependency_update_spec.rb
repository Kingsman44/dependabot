# frozen_string_literal: true

describe Job::Triggers::SingleDependencyUpdate do
  subject(:trigger_update) do
    described_class.call(
      dependency_name: dependency_name,
      package_ecosystem: package_ecosystem,
      project_name: project_name,
      ignore_rules: ignore_rules
    )
  end

  let(:dependency_name) { "rspec" }
  let(:package_ecosystem) { "bundler" }
  let(:directory) { "/" }
  let(:project_name) { project.name }
  let(:ignore_rules) { true }
  let(:force_recreate) { false }
  let(:config_entry) { project.configuration.entry(package_ecosystem: package_ecosystem, directory: directory) }

  let(:project) { build(:project) }

  before do
    allow(Dependabot::Update::Runner).to receive(:call)
  end

  context "without specific project name" do
    let(:project_name) { nil }

    before do
      allow(Project).to receive(:all).and_return([project, build(:project)])
    end

    context "with valid existing project" do
      it "triggers updates" do
        trigger_update

        expect(Dependabot::Update::Runner).to have_received(:call).twice
        expect(Dependabot::Update::Runner).to have_received(:call).with(
          dependency_name: dependency_name,
          config_entry: config_entry,
          project_name: project.name,
          ignore_rules: ignore_rules,
          force_recreate: force_recreate
        ).once
      end
    end

    context "without valid existing project" do
      let(:package_ecosystem) { "npm" }

      it "raises error on no valid configurations" do
        expect { trigger_update }.to raise_error("No configurations found for requested dependency update")
      end
    end
  end

  context "with specific project name", :integration do
    before do
      project.save!
    end

    it "triggers updates" do
      trigger_update

      expect(Dependabot::Update::Runner).to have_received(:call).with(
        dependency_name: dependency_name,
        config_entry: config_entry,
        project_name: project.name,
        ignore_rules: ignore_rules,
        force_recreate: force_recreate
      ).once
    end

    context "with errors during update" do
      before do
        allow(Dependabot::Update::Runner).to receive(:call).and_raise(StandardError)
      end

      it "fails update run" do
        expect { trigger_update }.to raise_error(
          "One or more errors occurred while updating #{dependency_name} for #{package_ecosystem}"
        )
      end
    end
  end

  context "with standalone mode", :standalone do
    let(:project_name) { project.name }
    let(:configuration) { project.configuration }

    before do
      allow(Dependabot::Config::Fetcher).to receive(:call).and_return(configuration)
    end

    it "triggers update for single dependency" do
      trigger_update

      expect(Dependabot::Update::Runner).to have_received(:call).with(
        dependency_name: dependency_name,
        config_entry: config_entry,
        project_name: project_name,
        ignore_rules: ignore_rules,
        force_recreate: force_recreate
      )
    end
  end
end
