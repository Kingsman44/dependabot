# frozen_string_literal: true

describe Container::Compose::Runner do
  subject(:create_container) do
    described_class.call(
      package_ecosystem: ecosystem,
      task_name: task_name,
      task_args: task_args,
      project_name: project_name,
      **proxy_args
    )
  end

  let(:project_name) { "test-project" }
  let(:ecosystem) { "bundler" }
  let(:directory) { "/" }
  let(:sha) { "123" }
  let(:task_name) { "update" }
  let(:task_args) { [project_name, ecosystem, directory] }
  let(:always_pull) { false }
  let(:success) { true }
  let(:exitstatus) { 0 }
  let(:cert_file) { nil }
  let(:proxy_args) { {} }

  let(:wait_thr) do
    instance_double(
      Process::Waiter,
      value: instance_double(Process::Status, success?: success, exitstatus: exitstatus)
    )
  end

  let(:stdin) { instance_double(IO, close: nil) }
  let(:err) { instance_double(IO, read: "command error output") }
  let(:out) { instance_double(IO, read: "command output\n") }

  let(:base_image) { "image:tag" }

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

  let(:compose_cmd) do
    [
      "docker", "compose", "-f", "-", "run", "--no-TTY", "--quiet-pull",
      "--name", "updater-#{ecosystem}-#{sha}-#{sha}", "updater",
      "bundle", "exec", "rake", "dependabot:#{task_name}[#{project_name},#{ecosystem},#{directory}]"
    ]
  end

  let(:pull_cmd) { ["docker", "pull", "--quiet", "image-bundler:latest"] }

  let(:env) do
    {
      "BASE_IMAGE" => base_image,
      "SETTINGS__DEPLOY_MODE" => "compose",
      "SETTINGS__UPDATER_IMAGE_PATTERN" => "image-%<package_ecosystem>s:latest",
      "SETTINGS__COMPOSE_UPDATER_ALWAYS_PULL" => always_pull.to_s,
      "SSL_CERT_FILE" => cert_file
    }.compact
  end

  before do
    allow(Open3).to receive(:popen3).and_yield(stdin, out, err, wait_thr)
    allow(YAML).to receive(:load_file).with("docker-compose.yml", aliases: true).and_return(compose_hash)
    allow(SecureRandom).to receive(:alphanumeric).and_return(sha)
    allow(stdin).to receive(:write).with(kind_of(String))
    allow(out).to receive(:each).and_yield("command output\n")
  end

  around do |example|
    with_env(env) { example.run }
  end

  context "with success", :aggregate_failures do
    it "executes updater compose command and prints output" do
      expect { create_container }.to output(out.read).to_stdout

      expect(Open3).not_to have_received(:popen3).with(*pull_cmd)
      expect(Open3).to have_received(:popen3).with(*compose_cmd)
      expect(stdin).to have_received(:write).with(kind_of(String))
      expect(stdin).to have_received(:close)
    end
  end

  context "with failure" do
    let(:success) { false }
    let(:exitstatus) { 1 }

    before do
      allow($stdout).to receive(:puts)
    end

    it "raises Container::Failure error with stderr output" do
      expect { create_container }.to raise_error(
        Container::Failure,
        "Command '#{compose_cmd.join(' ')}' failed with code: #{exitstatus}! Stderr output:\ncommand error output"
      )
    end
  end

  context "with pull updater image set to true" do
    let(:always_pull) { true }

    it "pulls updater image before running update", :aggregate_failures do
      expect { create_container }.to output(out.read).to_stdout

      expect(Open3).to have_received(:popen3).with(*pull_cmd)
      expect(Open3).to have_received(:popen3).with(*compose_cmd)
    end
  end

  context "with custom ssl cert file" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }

    after { File.unlink(cert_file) }

    it "includes CUSTOM_CA_CERT in updater environment" do
      expect { create_container }.to output(out.read).to_stdout

      expect(stdin).to have_received(:write).with(kind_of(String)) do |yaml|
        conf = YAML.safe_load(yaml)
        updater_env = conf.dig("services", "updater", "environment")
        expect(updater_env["CUSTOM_CA_CERT"]).to eq(Base64.strict_encode64("cert content"))
        expect(updater_env).not_to have_key("SSL_CERT_FILE")
      end
    end
  end

  context "with deny_vars" do
    let(:proxy_args) { { deny_vars: %w[SETTINGS__GITLAB_ACCESS_TOKEN] } }

    before { allow($stdout).to receive(:puts) }

    it "removes denied vars and SSL_CERT_FILE from compose environment" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)) do |yaml|
        conf = YAML.safe_load(yaml)
        updater_env = conf.dig("services", "updater", "environment")
        expect(updater_env).not_to have_key("SETTINGS__GITLAB_ACCESS_TOKEN")
        expect(updater_env).not_to have_key("SSL_CERT_FILE")
        expect(updater_env).to include("SETTINGS__METRICS" => "false")
      end
    end
  end

  context "with proxy_config" do
    let(:proxy_image) { "ghcr.io/dependabot/dependabot-updater-proxy:latest" }
    let(:allocated_port) { 54_321 }
    let(:proxy_config) do
      Dependabot::Proxy::Config.new(
        proxy_image: proxy_image,
        ca_cert: "ca-cert-pem",
        ca_key: "ca-key-pem",
        config_json: '{"all_credentials":[]}',
        custom_cert: nil
      )
    end
    let(:proxy_args) do
      { proxy_config: proxy_config, deny_vars: %w[SETTINGS__GITLAB_ACCESS_TOKEN] }
    end

    before do
      allow($stdout).to receive(:puts)

      tcp_server = instance_double(TCPServer, addr: ["AF_INET", allocated_port, "127.0.0.1", "127.0.0.1"], close: nil)
      allow(TCPServer).to receive(:new).with("127.0.0.1", 0).and_return(tcp_server)
    end

    it "adds proxy service to compose configuration", :aggregate_failures do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        conf = YAML.safe_load(yaml)
        proxy = conf.dig("services", "proxy")
        expect(proxy["image"]).to eq(proxy_image)
        expect(proxy["network_mode"]).to eq("host")
        expect(proxy["cap_drop"]).to eq(["ALL"])
        expect(proxy["command"]).to eq(["-addr", ":#{allocated_port}"])
        expect(proxy.dig("environment", "PROXY_CONFIG")).to eq(Base64.strict_encode64(proxy_config.config_json))
      end
    end

    it "sets updater to depend on proxy" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        conf = YAML.safe_load(yaml)
        depends_on = conf.dig("services", "updater", "depends_on")
        expect(depends_on).to eq({ "proxy" => { "condition" => "service_started" } })
      end
    end

    it "injects proxy env vars into updater environment" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        conf = YAML.safe_load(yaml)
        updater_env = conf.dig("services", "updater", "environment")
        expect(updater_env["http_proxy"]).to eq("http://localhost:#{allocated_port}")
        expect(updater_env["https_proxy"]).to eq("http://localhost:#{allocated_port}")
        expect(updater_env["PROXY_CA_CERT"]).to eq(Base64.strict_encode64(proxy_config.ca_cert))
      end
    end

    it "strips credential env vars from updater" do
      create_container

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        conf = YAML.safe_load(yaml)
        updater_env = conf.dig("services", "updater", "environment")
        expect(updater_env).not_to have_key("SETTINGS__GITLAB_ACCESS_TOKEN")
        expect(updater_env).not_to have_key("SSL_CERT_FILE")
      end
    end

    it "runs compose rm after update" do
      create_container

      compose_rm_cmd = ["docker", "compose", "-f", "-", "rm"]
      expect(Open3).to have_received(:popen3).with(*compose_rm_cmd)
    end

    it "collects proxy logs after update" do
      create_container

      expect(Open3).to have_received(:popen3).with(
        "docker", "compose", "-f", "-", "logs", "proxy", "--no-color", "--no-log-prefix"
      )
    end

    context "with custom cert" do
      let(:proxy_config) do
        Dependabot::Proxy::Config.new(
          proxy_image: proxy_image,
          ca_cert: "ca-cert-pem",
          ca_key: "ca-key-pem",
          config_json: '{"all_credentials":[]}',
          custom_cert: "custom-cert-content"
        )
      end

      it "passes custom cert to both proxy and updater" do
        create_container

        expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
          conf = YAML.safe_load(yaml)
          proxy_env = conf.dig("services", "proxy", "environment")
          updater_env = conf.dig("services", "updater", "environment")
          encoded = Base64.strict_encode64("custom-cert-content")
          expect(proxy_env["PROXY_CUSTOM_CA_CERT"]).to eq(encoded)
          expect(updater_env["CUSTOM_CA_CERT"]).to eq(encoded)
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
          conf = YAML.safe_load(yaml)
          proxy_env = conf.dig("services", "proxy", "environment")
          expect(proxy_env["http_proxy"]).to eq("http://corporate:8080")
          expect(proxy_env["HTTPS_PROXY"]).to eq("http://corporate:8080")
        end
      end
    end

    context "when compose down fails" do
      before do
        call_count = 0
        allow(Open3).to receive(:popen3) do |*args, &block|
          call_count += 1
          if args == ["docker", "compose", "-f", "-", "down"]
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
end
