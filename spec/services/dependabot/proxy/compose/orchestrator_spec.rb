# frozen_string_literal: true

describe Dependabot::Proxy::Compose::Orchestrator do
  subject(:orchestrate) do
    described_class.call(
      proxy_config: proxy_config,
      container_name: container_name,
      network_name: network_name
    ) { |url| block_calls << url }
  end

  let(:container_name) { "proxy-bundler-abc123-def45" }
  let(:network_name) { "dependabot-proxy-abc123-def45" }
  let(:block_calls) { [] }

  let(:ca_cert_pem) { "-----BEGIN CERTIFICATE-----\ntest-cert\n-----END CERTIFICATE-----\n" }
  let(:ca_key_pem) { "-----BEGIN RSA PRIVATE KEY-----\ntest-key\n-----END RSA PRIVATE KEY-----\n" }
  let(:proxy_image) { "ghcr.io/dependabot/dependabot-updater-proxy:latest" }
  let(:config_json) { '{"all_credentials":[],"ca":{"cert":"...","key":"..."}}' }
  let(:cert_file) { nil }
  let(:proxy_url) { "http://#{container_name}:1080" }

  let(:proxy_config) do
    Dependabot::Proxy::Config.new(
      proxy_image: proxy_image,
      ca_cert: ca_cert_pem,
      ca_key: ca_key_pem,
      config_json: config_json,
      cert_file: cert_file
    )
  end

  let(:success) { true }
  let(:exitstatus) { 0 }

  let(:wait_thr) do
    instance_double(
      Process::Waiter,
      value: instance_double(Process::Status, success?: success, exitstatus: exitstatus)
    )
  end

  let(:stdin) { instance_double(IO, close: nil) }
  let(:err) { instance_double(IO, read: "") }
  let(:out) { [] }

  before do
    allow(Open3).to receive(:popen3).and_yield(stdin, out, err, wait_thr)
    allow(Open3).to receive(:capture2e).and_return(["", instance_double(Process::Status, success?: true)])
    allow(stdin).to receive(:write)
  end

  it "creates the Docker network" do
    orchestrate
    expect(Open3).to have_received(:popen3).with("docker", "network", "create", network_name)
  end

  it "creates proxy container with correct arguments" do
    orchestrate

    expect(Open3).to have_received(:popen3).with(
      "docker", "create",
      "--name", container_name,
      "--network", network_name,
      "--entrypoint", "sh",
      "--cap-drop", "ALL",
      proxy_image,
      "-c", "update-ca-certificates 2>/dev/null; exec /update-job-proxy"
    )
  end

  it "copies config and certs into proxy container", :aggregate_failures do
    orchestrate

    expect(Open3).to have_received(:popen3)
      .with("docker", "cp", kind_of(String), "#{container_name}:/config.json")
    expect(Open3).to have_received(:popen3)
      .with("docker", "cp", kind_of(String),
            "#{container_name}:/usr/local/share/ca-certificates/proxy-ca.crt")
    expect(Open3).to have_received(:popen3)
      .with("docker", "cp", kind_of(String), "#{container_name}:/etc/ssl/private/proxy-ca.key")
  end

  it "starts proxy container" do
    orchestrate
    expect(Open3).to have_received(:popen3).with("docker", "start", container_name)
  end

  it "yields proxy URL to the block" do
    orchestrate
    expect(block_calls).to eq([proxy_url])
  end

  it "collects proxy logs after completion" do
    orchestrate
    expect(Open3).to have_received(:capture2e).with("docker", "logs", container_name)
  end

  it "cleans up proxy container and network", :aggregate_failures do
    orchestrate

    expect(Open3).to have_received(:popen3).with("docker", "stop", container_name)
    expect(Open3).to have_received(:popen3).with("docker", "rm", "-f", container_name)
    expect(Open3).to have_received(:popen3).with("docker", "network", "rm", network_name)
  end

  context "when block raises" do
    subject(:orchestrate) do
      described_class.call(
        proxy_config: proxy_config,
        container_name: container_name,
        network_name: network_name
      ) { raise StandardError, "updater failed" }
    end

    it "still cleans up proxy resources", :aggregate_failures do
      expect { orchestrate }.to raise_error(StandardError, "updater failed")

      expect(Open3).to have_received(:popen3).with("docker", "stop", container_name)
      expect(Open3).to have_received(:popen3).with("docker", "rm", "-f", container_name)
      expect(Open3).to have_received(:popen3).with("docker", "network", "rm", network_name)
    end
  end

  context "with user proxy env vars" do
    around do |example|
      with_env("http_proxy" => "http://corporate:8080", "HTTPS_PROXY" => "http://corporate:8080") do
        example.run
      end
    end

    it "forwards user proxy vars to proxy container" do
      orchestrate

      expect(Open3).to have_received(:popen3).with(
        "docker", "create",
        "--name", container_name,
        "--network", network_name,
        "--entrypoint", "sh",
        "--cap-drop", "ALL",
        "-e", "http_proxy=http://corporate:8080",
        "-e", "HTTPS_PROXY=http://corporate:8080",
        proxy_image,
        "-c", "update-ca-certificates 2>/dev/null; exec /update-job-proxy"
      )
    end
  end

  context "with custom ssl cert file" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }

    after { File.unlink(cert_file) }

    it "mounts cert into proxy container" do
      orchestrate

      expect(Open3).to have_received(:popen3).with(
        "docker", "create",
        "--name", container_name,
        "--network", network_name,
        "--entrypoint", "sh",
        "--cap-drop", "ALL",
        "-v", "#{cert_file}:/usr/local/share/ca-certificates/custom-ca-cert.crt:ro",
        proxy_image,
        "-c", "update-ca-certificates 2>/dev/null; exec /update-job-proxy"
      )
    end
  end

  context "when proxy log collection fails" do
    before do
      allow(Open3).to receive(:capture2e).with("docker", "logs", container_name)
                                         .and_raise(StandardError, "logs unavailable")
    end

    it "does not raise and still cleans up", :aggregate_failures do
      orchestrate
      expect(Open3).to have_received(:popen3).with("docker", "stop", container_name)
    end
  end

  context "when cleanup step fails" do
    before do
      stop_fail_thr = instance_double(
        Process::Waiter,
        value: instance_double(Process::Status, success?: false, exitstatus: 1)
      )
      stop_err = instance_double(IO, read: "stop failed")

      allow(Open3).to receive(:popen3) do |*args, &block|
        if args == ["docker", "stop", container_name]
          block.call(stdin, out, stop_err, stop_fail_thr)
        else
          block.call(stdin, out, err, wait_thr)
        end
      end
    end

    it "continues cleanup despite individual step failures", :aggregate_failures do
      orchestrate

      expect(Open3).to have_received(:popen3).with("docker", "rm", "-f", container_name)
      expect(Open3).to have_received(:popen3).with("docker", "network", "rm", network_name)
    end
  end
end
