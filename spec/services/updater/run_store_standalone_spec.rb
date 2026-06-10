# frozen_string_literal: true

describe Updater::RunStore, :standalone do
  subject(:store) { described_class.new }

  let(:update_job) { build(:update_job) }
  let(:configuration) { build(:configuration, config_yaml: config_yaml) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: default
    YAML
  end

  let(:standalone_env) do
    {
      "DEPENDABOT_JOB_ID" => "12345",
      "DEPENDABOT_JOB_TOKEN" => "job-token",
      "STANDALONE_PROJECT_NAME" => "group/project",
      "STANDALONE_PACKAGE_ECOSYSTEM" => "bundler",
      "STANDALONE_DIRECTORY" => "/",
      "STANDALONE_CONFIG_NAME" => "default"
    }
  end

  after { described_class.reset! }

  it "holds the current standalone run in memory", :aggregate_failures do
    run = store.create_run!(update_job: update_job)

    expect(store.run).to eq(run)
    expect(store.find(nil)).to eq(run)
    expect(run).to be_running
    expect(run.job_token).to be_present
  end

  it "initializes the singleton from standalone job env", :aggregate_failures do
    allow(Dependabot::Config::Fetcher).to receive(:call).with("group/project").and_return(configuration)

    with_env(standalone_env) { described_class.initialize_from_environment! }

    run = described_class.instance.run
    expect(run.id).to eq("12345")
    expect(run.job_token).to eq("job-token")
    expect(described_class.instance.find("12345")).to eq(run)
    expect(run.job).to have_attributes(
      name: "default", package_ecosystem: "bundler", directory: "/"
    )
  end

  context "with directories option" do
    let(:standalone_env) { super().except("STANDALONE_DIRECTORY") }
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

    it "initializes a multi-directory standalone job", :aggregate_failures do
      allow(Dependabot::Config::Fetcher).to receive(:call).with("group/project").and_return(configuration)

      with_env(standalone_env) { described_class.initialize_from_environment! }

      expect(described_class.instance.run.job).to have_attributes(
        name: "default", package_ecosystem: "bundler"
      )
    end
  end

  it "returns a process-wide singleton" do
    instance = described_class.instance

    expect(described_class.instance).to be(instance)
  end

  it "resets the singleton", :aggregate_failures do
    first = described_class.instance
    described_class.reset!

    expect(described_class.instance).not_to be(first)
  end
end
