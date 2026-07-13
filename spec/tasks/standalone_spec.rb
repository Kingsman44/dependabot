# frozen_string_literal: true

describe "standalone rake tasks", :standalone do # rubocop:disable RSpec/DescribeClass
  include_context "with rake helper"

  describe "standalone:prepare" do
    let(:task_name) { "standalone:prepare" }
    let(:update_job) { instance_double(Update::Job) }
    let(:ssl_cert) { nil }

    before do
      allow(Sqlite::Database).to receive(:reset!)
      allow(StandaloneConfig).to receive_messages(
        project_name: "group/project",
        package_ecosystem: "bundler",
        directory: "/",
        configuration_entry_name: "default",
        ssl_cert: ssl_cert
      )
      allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(true)
      allow(Standalone::Setup::JobCreator).to receive(:call).and_return(update_job)
      allow(Standalone::Setup::RunCreator).to receive(:call)
      allow(Standalone::ProxyConfigWriter).to receive(:call)
      allow(Standalone::VulnerabilityFetcher).to receive(:call)
    end

    it "prepares the job environment without creating a run", :aggregate_failures do
      task.invoke

      expect(Sqlite::Database).to have_received(:reset!)
      expect(Standalone::Setup::JobCreator).to have_received(:call).with(
        project_name: "group/project", package_ecosystem: "bundler", directory: "/", config_name: "default"
      )
      expect(Standalone::VulnerabilityFetcher).to have_received(:call).with(update_job)
      expect(Standalone::Setup::RunCreator).not_to have_received(:call)
    end

    it "writes proxy configuration for the created job" do
      task.invoke

      expect(Standalone::ProxyConfigWriter).to have_received(:call).with(update_job)
    end

    context "with credential proxy disabled" do
      before do
        allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(false)
      end

      it "skips proxy configuration" do
        task.invoke

        expect(Standalone::ProxyConfigWriter).not_to have_received(:call)
      end
    end

    context "with a custom certificate" do
      let(:ssl_cert) { Base64.strict_encode64("custom certificate") }

      around do |example|
        with_env(CertWrapper::SSL_CERT_FILE_VAR_NAME => "/tmp/custom-ca.pem") { example.run }
      end

      before do
        allow(File).to receive(:write)
      end

      it "writes the decoded certificate" do
        task.invoke

        expect(File).to have_received(:write).with("/tmp/custom-ca.pem", "custom certificate")
      end
    end

    context "when setup fails" do
      let(:error) { RuntimeError.new("setup failed") }

      before do
        allow(Standalone::Setup::JobCreator).to receive(:call).and_raise(error)
        allow(ApplicationHelper).to receive(:log_error)
      end

      it "logs the error and exits with status one", :aggregate_failures do
        expect { task.invoke }.to raise_error(SystemExit) { |exit_error| expect(exit_error.status).to eq(1) }
        expect(ApplicationHelper).to have_received(:log_error).with(error)
      end
    end
  end

  describe "standalone:create_run" do
    let(:task_name) { "standalone:create_run" }

    before do
      allow(StandaloneConfig).to receive_messages(project_name: "group/project", security_updates_only: true)
      allow(Standalone::Setup::RunCreator).to receive(:call)
    end

    it "creates the run after updater startup" do
      task.invoke

      expect(Standalone::Setup::RunCreator).to have_received(:call).with(
        project_name: "group/project",
        security_updates_only: true
      )
    end

    context "when run creation fails" do
      let(:error) { RuntimeError.new("run failed") }

      before do
        allow(Standalone::Setup::RunCreator).to receive(:call).and_raise(error)
        allow(ApplicationHelper).to receive(:log_error)
      end

      it "logs the error and exits with status one", :aggregate_failures do
        expect { task.invoke }.to raise_error(SystemExit) { |exit_error| expect(exit_error.status).to eq(1) }
        expect(ApplicationHelper).to have_received(:log_error).with(error)
      end
    end
  end
end
