# frozen_string_literal: true

describe Standalone::Setup::JobCreator, :standalone do
  subject(:create_job) do
    described_class.call(
      project_name: project_name,
      package_ecosystem: "bundler",
      directory: directory,
      config_name: config_name
    )
  end

  let(:project_name) { build(:project, namespace: "group").name }
  let(:directory) { "/" }
  let(:config_name) { "default" }
  let(:configuration) { build(:configuration, project_name: project_name, config_yaml: config_yaml) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: default
          security-updates: true
          schedule:
            interval: weekly
    YAML
  end

  before do
    allow(Dependabot::Config::Fetcher).to receive(:call).with(project_name).and_return(configuration)
  end

  it "persists the selected job and configuration", :aggregate_failures do
    job = create_job

    expect(job).to be_persisted
    expect(job).to have_attributes(name: "default", package_ecosystem: "bundler", directory: "/")
    expect(job.project.configuration.updates).to include(include(name: "default", security_updates: true))
    expect(job.project.gitlab_access_token).to be_blank
  end

  context "when selecting only by config name" do
    let(:directory) { nil }

    it "uses the selected entry directory" do
      expect(create_job.directory).to eq("/")
    end
  end

  context "without a directory or config name" do
    let(:directory) { nil }
    let(:config_name) { nil }

    it "rejects the incomplete selection" do
      expect { create_job }.to raise_error(RuntimeError, "Either directory or config_name is required")
    end
  end

  context "without a matching config entry" do
    let(:directory) { nil }
    let(:config_name) { "missing" }

    it "reports the unmatched selection" do
      expect { create_job }.to raise_error(RuntimeError, /No standalone configuration entry matched/)
    end
  end
end
