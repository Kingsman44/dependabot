# frozen_string_literal: true

describe Container::Compose::Proxy, type: :service do
  subject(:create_container) do
    runner_class.call(
      package_ecosystem: ecosystem,
      task_name: task_name,
      task_args: task_args,
      project_name: project_name,
      proxy_config: proxy_config,
      deny_vars: %w[SETTINGS__GITLAB_ACCESS_TOKEN]
    )
  end

  let(:runner_class) do
    Class.new(Container::Compose::Runner).tap do |klass|
      klass.prepend(described_class)
    end
  end

  let(:project_name) { "test-project" }
  let(:ecosystem) { "bundler" }
  let(:directory) { "/" }
  let(:sha) { "123" }
  let(:task_name) { "update" }
  let(:task_args) { [project_name, ecosystem, directory] }
  let(:allocated_port) { 54_321 }
  let(:cert_file) { nil }

  let(:proxy_image) { "ghcr.io/dependabot/dependabot-updater-proxy:latest" }
  let(:proxy_config) do
    Dependabot::Proxy::Config.new(
      proxy_image: proxy_image,
      ca_cert: "ca-cert-pem",
      ca_key: "ca-key-pem",
      config_json: '{"all_credentials":[]}'
    )
  end

  let(:wait_thr) do
    instance_double(
      Process::Waiter,
      value: instance_double(Process::Status, success?: true, exitstatus: 0)
    )
  end

  let(:stdin) { instance_double(IO, close: nil) }
  let(:err) { instance_double(IO, read: "") }
  let(:out) { instance_double(IO, read: "command output\n") }

  let(:compose_hash) do
    {
      "x-updater" => {
        "network_mode" => "host",
        "environment" => {
          "SETTINGS__METRICS" => "false",
          "SETTINGS__GITLAB_ACCESS_TOKEN" => "glpat-secret",
          "SSL_CERT_FILE" => "/etc/ssl/custom/tls-ca-bundle.pem"
        }
      }
    }
  end

  let(:env) do
    {
      "BASE_IMAGE" => "image:tag",
      "SETTINGS__DEPLOY_MODE" => "compose",
      "SETTINGS__UPDATER_IMAGE_PATTERN" => "image-%<package_ecosystem>s:latest",
      "SSL_CERT_FILE" => cert_file
    }
  end

  let(:proxy_service) do
    {
      "image" => proxy_image,
      "network_mode" => "host",
      "cap_drop" => ["ALL"],
      "command" => ["-addr", ":#{allocated_port}"],
      "healthcheck" => {
        "test" => ["CMD-SHELL", "nc -z localhost #{allocated_port}"],
        "interval" => "1s",
        "timeout" => "2s",
        "retries" => 10
      },
      "environment" => { "PROXY_CONFIG" => Base64.strict_encode64(proxy_config.config_json) }
    }
  end

  before do
    allow(Open3).to receive(:popen3).and_yield(stdin, out, err, wait_thr)
    allow(YAML).to receive(:load_file).with("docker-compose.yml", aliases: true).and_return(compose_hash)
    allow(SecureRandom).to receive(:alphanumeric).and_return(sha)
    allow(stdin).to receive(:write).with(kind_of(String))
    allow(out).to receive(:each).and_yield("command output\n")
    allow($stdout).to receive(:puts)

    allow(TCPServer).to receive(:new)
      .with("127.0.0.1", 0)
      .and_return(instance_double(TCPServer, addr: ["AF_INET", allocated_port, "127.0.0.1", "127.0.0.1"], close: nil))
  end

  around do |example|
    with_env(env) { example.run }
  end

  it "adds proxy service to compose configuration", :aggregate_failures do
    create_container

    expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
      expect(YAML.safe_load(yaml).dig("services", "proxy")).to eq(proxy_service)
    end
  end

  it "sets updater to depend on healthy proxy" do
    create_container

    expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
      expect(YAML.safe_load(yaml).dig("services", "updater", "depends_on")).to eq({
        "proxy" => { "condition" => "service_healthy" }
      })
    end
  end

  it "injects proxy env vars into updater environment" do
    create_container

    expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
      expect(YAML.safe_load(yaml).dig("services", "updater", "environment")).to include(
        "http_proxy" => "http://localhost:#{allocated_port}",
        "https_proxy" => "http://localhost:#{allocated_port}",
        "PROXY_CA_CERT" => Base64.strict_encode64(proxy_config.ca_cert)
      )
    end
  end

  it "strips credential env vars from updater" do
    create_container

    expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
      expect(YAML.safe_load(yaml).dig("services", "updater", "environment").keys).not_to include(
        "SETTINGS__GITLAB_ACCESS_TOKEN",
        "SSL_CERT_FILE"
      )
    end
  end

  it "runs compose down after update" do
    create_container

    compose_down_cmd = [
      "docker", "compose", "-f", "-",
      "--progress", "json",
      "--project-name", "updater-#{ecosystem}-#{sha}-#{sha}",
      "down"
    ]
    expect(Open3).to have_received(:popen3).with(*compose_down_cmd)
  end

  it "collects proxy logs after update" do
    create_container

    compose_logs_cmd = [
      "docker", "compose", "-f", "-",
      "--progress", "json",
      "--project-name", "updater-#{ecosystem}-#{sha}-#{sha}",
      "logs", "proxy", "--no-color", "--no-log-prefix"
    ]
    expect(Open3).to have_received(:popen3).with(*compose_logs_cmd)
  end

  context "with custom cert" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }

    it "passes custom cert to proxy service" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        expect(YAML.safe_load(yaml).dig("services", "proxy", "environment")).to include(
          "PROXY_CUSTOM_CA_CERT" => Base64.strict_encode64(File.read(cert_file))
        )
      end
    end
  end

  context "with user proxy env vars" do
    around do |example|
      with_env(env.merge("http_proxy" => "http://corporate:8080", "HTTPS_PROXY" => "http://corporate:8080")) do
        example.run
      end
    end

    it "forwards user proxy vars to proxy service" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        expect(YAML.safe_load(yaml).dig("services", "proxy", "environment")).to include(
          "http_proxy" => "http://corporate:8080",
          "HTTPS_PROXY" => "http://corporate:8080"
        )
      end
    end
  end

  context "with github access token configured" do
    before do
      allow(CredentialsConfig).to receive(:github_access_token).and_return("ghp-secret")
    end

    it "injects blank github token env var to updater" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        expect(YAML.safe_load(yaml).dig("services", "updater", "environment")).to include(
          "SETTINGS__GITHUB_ACCESS_TOKEN" => ""
        )
      end
    end
  end

  context "when compose down fails" do
    let(:down_cmd) do
      [
        "docker", "compose", "-f", "-",
        "--progress", "json",
        "--project-name", "updater-#{ecosystem}-#{sha}-#{sha}",
        "down"
      ]
    end

    before do
      allow(Open3).to receive(:popen3) do |*args, &block|
        if args == down_cmd
          fail_thr = instance_double(
            Process::Waiter,
            value: instance_double(Process::Status, success?: false, exitstatus: 1)
          )
          fail_err = instance_double(IO, read: "down failed")
          block.call(stdin, out, fail_err, fail_thr)
        else
          block.call(stdin, out, err, wait_thr)
        end
      end
    end

    it "does not raise" do
      expect { create_container }.not_to raise_error
    end
  end
end
