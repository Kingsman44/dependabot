# frozen_string_literal: true

describe Container::Compose::Proxy, type: :service do
  subject(:create_container) do
    runner_class.call(
      package_ecosystem: ecosystem,
      command: command,
      env_vars: env_vars,
      project_name: project_name,
      proxy_config: proxy_config,
      secret_env_vars: %w[SETTINGS__GITLAB_ACCESS_TOKEN]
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
  let(:command) { "update_files" }
  let(:env_vars) do
    {
      "DEPENDABOT_JOB_ID" => "123",
      "DEPENDABOT_JOB_TOKEN" => "job-token",
      "DEPENDABOT_API_URL" => "http://localhost:3000/api/internal",
      "DEPENDABOT_JOB_PATH" => "/tmp/dependabot/job.json"
    }
  end
  let(:allocated_port) { 54_321 }
  let(:cert_file) { nil }

  let(:proxy_config) do
    Dependabot::Proxy::Config.new(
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
      "image" => UpdaterConfig.proxy_image,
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
    allow(SecureRandom).to receive(:alphanumeric).and_return(sha)
    allow(Thread).to receive(:new).and_yield.and_return(instance_double(Thread, value: err.read))

    allow(YAML).to receive(:load_file).and_call_original
    allow(YAML).to receive(:load_file).with("docker-compose.yml", aliases: true).and_return(compose_hash)

    allow($stdout).to receive(:puts)

    allow(stdin).to receive(:write).with(kind_of(String))
    allow(out).to receive(:map).and_yield("command output\n").and_return(["command output\n"])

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
      proxy = YAML.safe_load(yaml).dig("services", "proxy")
      expect(proxy).to include(
        "image" => UpdaterConfig.proxy_image,
        "network_mode" => "host",
        "cap_drop" => ["ALL"]
      )

      proxy_config_val = proxy.dig("environment", "PROXY_CONFIG")
      expect(EncryptHelper.decrypt_for_proxy(proxy_config_val)).to eq(proxy_config.config_json)

      expect(proxy.dig("environment", "SECRET_KEY_BASE")).to eq(Rails.application.secret_key_base)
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
      updater_env = YAML.safe_load(yaml).dig("services", "updater", "environment")
      expect(updater_env).to include(
        "http_proxy" => "http://localhost:#{allocated_port}",
        "HTTP_PROXY" => "http://localhost:#{allocated_port}",
        "https_proxy" => "http://localhost:#{allocated_port}",
        "HTTPS_PROXY" => "http://localhost:#{allocated_port}"
      )
      expect(EncryptHelper.decrypt_for_proxy(updater_env["PROXY_CA_CERT"])).to eq(proxy_config.ca_cert)
    end
  end

  context "with standalone mode", :standalone do
    let(:compose_hash) do
      super().merge(
        "services" => {
          "web" => {
            "image" => "image:tag",
            "environment" => {},
            "ports" => ["3000:3000"],
            "healthcheck" => { "test" => ["CMD", "curl", "-f", "localhost:3000/healthcheck"] }
          }
        }
      )
    end

    it "uses compose networking for proxy sidecar", :aggregate_failures do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        services = YAML.safe_load(yaml).fetch("services")

        expect(services.dig("proxy", "network_mode")).to be_nil
        expect(services.dig("updater", "network_mode")).to be_nil
        expect(services.dig("updater", "environment", "http_proxy")).to eq("http://proxy:#{allocated_port}")
      end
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

  it "collects proxy logs after update" do
    create_container

    compose_logs_cmd = [
      "docker", "compose", "-f", "-",
      "--progress", "plain",
      "--project-name", "updater-#{ecosystem}-#{sha}-#{sha}",
      "logs", "proxy", "--no-color", "--no-log-prefix"
    ]
    expect(Open3).to have_received(:popen3).with(*compose_logs_cmd)
  end

  context "with custom cert" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }

    it "passes encoded custom cert to proxy service" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        proxy_custom_cert = YAML.safe_load(yaml).dig("services", "proxy", "environment", "PROXY_CUSTOM_CA_CERT")
        expect(Base64.strict_decode64(proxy_custom_cert)).to eq(File.read(cert_file))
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

    it "sets github token configured flag for updater" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        expect(YAML.safe_load(yaml).dig("services", "updater", "environment")).to include(
          "SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED" => "true"
        )
      end
    end
  end
end
