# frozen_string_literal: true

describe Job::Triggers::DependencyUpdate, :aggregate_failures, :integration do
  subject(:service) { described_class }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:update_run) { create(:update_run, job: update_job) }
  let(:failures) { [] }

  before do
    allow(Dependabot::Update::Runner).to receive(:call)
    allow(UpdateFailures).to receive(:update_failures).and_return(failures)
  end

  it "runs dependency updates with run_id only" do
    service.call(update_run.id)

    expect(Dependabot::Update::Runner).to have_received(:call).with(
      project_name: project.name,
      config_entry: project.configuration.updates.first,
      run_id: update_run.id
    )
  end

  context "with update failures" do
    let(:failures) do
      [UpdateFailures.failure(StandardError.new("Test error"))]
    end

    it "raises Failure if there are update failures and saves execution details" do
      expect { service.call(update_run.id) }.to raise_error(Job::Triggers::DependencyUpdate::Failure)
      expect(update_run.reload.status).to eq(Update::Run::FAILED)
      expect(update_run.failures.map(&:message)).to eq(["Test error"])
      expect(project.reload.last_run_status).to eq(Update::Run::FAILED)
    end
  end

  context "with standalone mode", :standalone do
    subject(:dependency_update) { described_class.call(project.name, package_ecosystem, directory, config_name) }

    let(:config) { project.configuration.updates.first }
    let(:package_ecosystem) { config[:package_ecosystem] }
    let(:directory) { config[:directory] }
    let(:config_name) { nil }

    before do
      allow(Dependabot::Config::Fetcher).to receive(:call).and_return(project.configuration)
    end

    context "with single config entry" do
      it "runs dependency updates for the config entry" do
        expect { dependency_update }.not_to raise_error
        expect(Dependabot::Update::Runner).to have_received(:call).with(
          project_name: project.name,
          config_entry: config,
          run_id: nil
        )
      end
    end

    context "when no config entry matches ecosystem and directory" do
      let(:package_ecosystem) { "gomod" }
      let(:directory) { "/nonexistent" }

      it "raises ArgumentError with a descriptive message" do
        expect { dependency_update }.to raise_error(
          ArgumentError,
          "No configuration entries found for package-ecosystem: gomod, directory: /nonexistent"
        )
      end
    end

    context "when no config entry matches ecosystem without directory" do
      let(:package_ecosystem) { "gomod" }
      let(:directory) { nil }

      it "raises ArgumentError with a descriptive message" do
        expect { dependency_update }.to raise_error(
          ArgumentError,
          /No configuration entries found for package-ecosystem: gomod/
        )
      end
    end

    context "with named config and multiple directories" do
      let(:project) { create(:project, config_yaml: config_yaml) }
      let(:config_name) { "multi-dir-update" }
      let(:directory) { nil }

      let(:config_yaml) do
        <<~YAML
          version: 2
          updates:
            - package-ecosystem: bundler
              name: "#{config_name}"
              schedule:
                interval: weekly
              directories:
                - "/"
                - "/backend"
        YAML
      end

      it "runs dependency updates for all matching config entries" do
        expect { dependency_update }.not_to raise_error

        expect(Dependabot::Update::Runner).to have_received(:call).with(
          project_name: project.name,
          config_entry: project.configuration.updates.find { |e| e[:directory] == "/" },
          run_id: nil
        )

        expect(Dependabot::Update::Runner).to have_received(:call).with(
          project_name: project.name,
          config_entry: project.configuration.updates.find { |e| e[:directory] == "/backend" },
          run_id: nil
        )
      end
    end
  end
end
