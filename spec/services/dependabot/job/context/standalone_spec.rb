# frozen_string_literal: true

describe Dependabot::Job::Context::Standalone do
  subject(:context) do
    described_class.new(
      project_name: project_name,
      package_ecosystem: "bundler",
      directory: directory,
      config_name: config_name
    )
  end

  let(:project_name) { "group/project" }
  let(:directory) { nil }
  let(:config_name) { "default" }
  let(:configuration) { build(:configuration, project_name: project_name, config_yaml: config_yaml) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          name: default
          directories:
            - "/app"
            - "/frontend"
          schedule:
            interval: weekly
    YAML
  end

  before do
    allow(Dependabot::Config::Fetcher).to receive(:call).with(project_name).and_return(configuration)
  end

  it "exposes multi-directory standalone context", :aggregate_failures do
    expect(context.config_entry).to include(name: "default", directory: "/app")
    expect(context.directories).to eq(["/app", "/frontend"])
    expect(context.update_job).to have_attributes(name: "default", package_ecosystem: "bundler", directory: "/app")
  end

  context "with explicit directory" do
    let(:directory) { "/app" }

    it "returns the selected directory as a single directories entry", :aggregate_failures do
      expect(context.config_entry).to include(name: "default", directory: "/app")
      expect(context.directories).to eq(["/app"])
      expect(context.update_job).to have_attributes(directory: "/app")
    end
  end

  context "without config name" do
    let(:directory) { "/frontend" }
    let(:config_name) { nil }

    it "keeps directory-based standalone selection", :aggregate_failures do
      expect(context.config_entry).to include(directory: "/frontend")
      expect(context.directories).to eq(["/frontend"])
      expect(context.update_job).to have_attributes(directory: "/frontend")
    end
  end
end
