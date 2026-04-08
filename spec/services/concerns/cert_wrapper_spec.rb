# frozen_string_literal: true

describe CertWrapper do
  subject(:run_service) { test_service_class.call }

  let(:test_service_class) do
    Class.new(ApplicationService) do
      prepend CertWrapper

      def call
        # no-op base for testing the concern
      end

      # Expose log method for the concern
      def log(level, message)
        Rails.logger.send(level, message)
      end
    end
  end

  before do
    allow(Open3).to receive(:capture2e)
      .with("update-ca-certificates")
      .and_return(["", instance_double(Process::Status, success?: true)])
  end

  context "with PROXY_CA_CERT env var" do
    let(:ca_pem) { "-----BEGIN CERTIFICATE-----\nproxy-ca-cert\n-----END CERTIFICATE-----\n" }
    let(:ca_base64) { Base64.strict_encode64(ca_pem) }

    around do |example|
      with_env("PROXY_CA_CERT" => ca_base64) { example.run }
    end

    it "writes decoded cert to proxy CA path" do
      allow(File).to receive(:write)
      run_service

      expect(File).to have_received(:write).with(CertWrapper::PROXY_CA_CERT_PATH, ca_pem)
    end

    it "runs update-ca-certificates" do
      allow(File).to receive(:write)
      run_service

      expect(Open3).to have_received(:capture2e).with("update-ca-certificates")
    end

    it "sets NODE_EXTRA_CA_CERTS when not already set" do
      allow(File).to receive(:write)

      with_env("NODE_EXTRA_CA_CERTS" => nil) do
        run_service
        expect(ENV["NODE_EXTRA_CA_CERTS"]).to eq(CertWrapper::PROXY_CA_CERT_PATH)
      end
    end

    it "does not override existing NODE_EXTRA_CA_CERTS" do
      allow(File).to receive(:write)

      with_env("NODE_EXTRA_CA_CERTS" => "/existing/path") do
        run_service
        expect(ENV["NODE_EXTRA_CA_CERTS"]).to eq("/existing/path")
      end
    end

    it "skips SSL_CERT_FILE handling even when set" do
      allow(File).to receive(:write)
      allow(FileUtils).to receive(:cp)

      with_env("PROXY_CA_CERT" => ca_base64, "SSL_CERT_FILE" => "/some/cert.pem") do
        run_service
      end

      expect(FileUtils).not_to have_received(:cp)
    end
  end

  context "with SSL_CERT_FILE env var and no PROXY_CA_CERT" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "custom cert") } }

    around do |example|
      with_env("SSL_CERT_FILE" => cert_file, "SETTINGS__DEPLOY_MODE" => "compose") { example.run }
    end

    after { FileUtils.rm_f(cert_file) }

    before do
      allow(FileUtils).to receive(:cp)
      # Ensure LOCAL_CA_CERT doesn't exist
      allow(File).to receive(:file?).and_call_original
      allow(File).to receive(:file?).with(CertWrapper::LOCAL_CA_CERT).and_return(false)
    end

    it "copies cert to local CA bundle path" do
      run_service
      expect(FileUtils).to have_received(:cp).with(cert_file, CertWrapper::LOCAL_CA_CERT)
    end

    it "runs update-ca-certificates" do
      run_service
      expect(Open3).to have_received(:capture2e).with("update-ca-certificates")
    end
  end

  context "without any cert env vars" do
    around do |example|
      with_env("PROXY_CA_CERT" => nil, "SSL_CERT_FILE" => nil) { example.run }
    end

    it "does nothing" do
      run_service
      expect(Open3).not_to have_received(:capture2e)
    end
  end
end
