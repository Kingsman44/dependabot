# frozen_string_literal: true

describe Container::Compose::Runner do
  subject(:create_container) do
    described_class.call(
      run: run,
      internal_api_url: internal_api_url,
      command: command,
      proxy_config: proxy_config,
      secret_env_vars: %w[SETTINGS__GITLAB_ACCESS_TOKEN REGISTRY_TOKEN EMPTY_TOKEN]
    )
  end

  let(:run) { instance_double(Update::Run, id: 123, job_token: "job-token", job: update_job) }
  let(:update_job) { instance_double(Update::Job, package_ecosystem: ecosystem, project: project) }
  let(:project) { instance_double(Project, name: project_name) }
  let(:project_name) { "test-project" }
  let(:ecosystem) { "bundler" }
  let(:internal_api_url) { "http://localhost:3000/api/internal" }
  let(:sha) { "123" }
  let(:command) { "update_files" }
  let(:always_pull) { false }
  let(:merge_request_timeout) { "90" }
  let(:success) { true }
  let(:exitstatus) { 0 }
  let(:cert_file) { nil }
  let(:proxy_config) do
    Dependabot::Proxy::Config.new(
      ca_cert: "ca-cert-pem",
      ca_key: "ca-key-pem",
      config_json: '{"all_credentials":[]}'
    )
  end
  let(:env_vars) do
    {
      "DEPENDABOT_JOB_ID" => "123",
      "ENCRYPTED_DEPENDABOT_JOB_TOKEN" => kind_of(String),
      "DEPENDABOT_API_URL" => internal_api_url,
      "DEPENDABOT_JOB_PATH" => "/tmp/dependabot/job.json",
      "DEPENDABOT_PULL_REQUEST_TIMEOUT" => merge_request_timeout
    }
  end

  let(:wait_thr) do
    instance_double(
      Process::Waiter,
      value: instance_double(Process::Status, success?: success, exitstatus: exitstatus)
    )
  end

  let(:stdin) { instance_double(IO, close: nil) }
  let(:err) { instance_double(IO, read: "command error output") }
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
      },
      "services" => {
        "web" => {
          "image" => "image:tag",
          "depends_on" => { "postgres" => { "condition" => "service_healthy" } },
          "environment" => {
            "RAILS_ENV" => "production",
            "SETTINGS__APP_COMPONENT" => "web"
          },
          "ports" => ["3000:3000"],
          "command" => "rails server",
          "healthcheck" => { "test" => ["CMD", "curl", "-f", "localhost:3000/healthcheck"] }
        }
      }
    }
  end

  let(:cmd_base) do
    [
      "docker", "compose", "-f", "-",
      "--progress", "plain",
      "--project-name", "updater-#{ecosystem}-#{sha}-#{sha}"
    ]
  end

  let(:compose_cmd) { [*cmd_base, "run", "--no-TTY", "--quiet-pull", "--rm", "updater", command] }
  let(:down_cmd) { [*cmd_base, "down"] }

  let(:env) do
    {
      "BASE_IMAGE" => "image:tag",
      "SETTINGS__DEPLOY_MODE" => "compose",
      "SETTINGS__UPDATER_IMAGE_PATTERN" => "image-%<package_ecosystem>s:latest",
      "SETTINGS__COMPOSE_UPDATER_ALWAYS_PULL" => always_pull.to_s,
      "SETTINGS__MERGE_REQUEST_TIMEOUT" => merge_request_timeout,
      "SSL_CERT_FILE" => cert_file.to_s,
      "REGISTRY_TOKEN" => "token"
    }
  end

  before do
    allow(Open3).to receive(:popen3).and_yield(stdin, out, err, wait_thr)
    allow(YAML).to receive(:load_file).and_call_original
    allow(YAML).to receive(:load_file).with("docker-compose.yml", aliases: true).and_return(compose_hash)
    allow(SecureRandom).to receive(:alphanumeric).and_return(sha)
    allow(Thread).to receive(:new).and_yield.and_return(instance_double(Thread, value: err.read))
    allow(stdin).to receive(:write).with(kind_of(String))
    allow(out).to receive(:map).and_yield("command output\n").and_return(["command output\n"])
  end

  around do |example|
    with_env(env) { example.run }
  end

  context "with success", :aggregate_failures do
    it "executes updater compose command" do
      expect { create_container }.to output(/command output/).to_stdout

      expect(Open3).to have_received(:popen3).with(*compose_cmd).at_least(:once)
      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        services = YAML.safe_load(yaml).fetch("services")
        updater_env = services.dig("updater", "environment")

        expect(services.keys).to contain_exactly("updater", "proxy")
        expect(updater_env).to include("http_proxy" => kind_of(String), **env_vars)
        expect(EncryptHelper.decrypt_deterministic(updater_env["ENCRYPTED_DEPENDABOT_JOB_TOKEN"])).to eq("job-token")
        expect(updater_env.keys).not_to include("DEPENDABOT_JOB_TOKEN", "SETTINGS__GITLAB_ACCESS_TOKEN",
                                                "REGISTRY_TOKEN")
      end
    end

    it "executes cleanup command" do
      expect { create_container }.to output(/command output/).to_stdout

      expect(Open3).to have_received(:popen3).with(*down_cmd).once
    end
  end

  context "with updater log output" do
    let(:runner_out) do
      [
        "2026/06/10 07:12:27.000 INFO <job_1> Updater message\n",
        "multiline message\n",
        "2026/06/10 07:12:28.000 INFO Results:\n",
        "+---------------------------------------------+\n",
        "|     Changes to Dependabot Pull Requests     |\n",
        "+---------+-----------------------------------+\n",
        "| created | rails ( from 7.0.0 to 7.1.0 )     |\n",
        "+---------+-----------------------------------+\n",
        "Dependabot encountered '1' error(s) during execution.\n",
        "+-----------------+\n",
        "|      Errors     |\n",
        "+-----------------+\n",
        "| unknown_error   |\n",
        "+-----------------+\n",
        "[2026-06-11 14:46:45.000] INFO -- Worker message\n"
      ]
    end

    let(:update_logs) do
      [
        {
          timestamp: Time.new(2026, 6, 10, 7, 12, 27, "+00:00"),
          level: "INFO",
          message: "Updater message\nmultiline message\n",
          app_component: "updater"
        },
        {
          timestamp: Time.new(2026, 6, 11, 14, 46, 45, "+00:00"),
          level: "INFO",
          message: "Worker message\n",
          app_component: "worker"
        }
      ]
    end

    before do
      allow(AppConfig).to receive(:app_component).and_return("worker")
      allow(Open3).to receive(:popen3).with(*compose_cmd).and_yield(stdin, runner_out, err, wait_thr)

      Current.reset
      Current.job_labels = ["dep_update"]
    end

    around do |example|
      RequestStore.fetch(:context) { [] }.push({ job: "dep_update", app_component: "worker" })
      example.run
      RequestStore.fetch(:context) { [] }.clear
    end

    it "formats streamed updater logs" do
      expect { create_container }.to output(<<~MSG).to_stdout
        [2026-06-10 07:12:27.000] INFO  -- [dep_update] Updater message
        multiline message
        [2026-06-11 14:46:45.000] INFO  -- [dep_update] Worker message
        command output
      MSG

      expect(Current.update_logs).to include(*update_logs)
      messages = Current.update_logs.pluck(:message).join
      expect(messages).not_to include("Results:", "Changes to Dependabot Pull Requests", "unknown_error")
    end
  end

  context "with a custom merge request timeout" do
    let(:merge_request_timeout) { "1200" }

    it "passes the timeout to the updater" do
      expect { create_container }.to output(/command output/).to_stdout

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        expect(YAML.safe_load(yaml).dig("services", "updater", "environment")).to include(env_vars)
      end
    end
  end

  context "with failure" do
    let(:success) { false }
    let(:exitstatus) { 1 }

    before { allow($stdout).to receive(:puts) }

    it "raises Container::Failure error with stderr output" do
      expect { create_container }.to raise_error(
        Container::Failure,
        "Command '#{compose_cmd.join(' ')}' failed with code: #{exitstatus}! Stderr output:\ncommand error output"
      )
    end
  end

  context "with pull updater image set to true" do
    let(:always_pull) { true }

    it "does not pull updater image because proxy mode builds services from the same compose file",
       :aggregate_failures do
      expect { create_container }.to output(/command output/).to_stdout

      expect(Open3).to have_received(:popen3).with(*compose_cmd)
    end
  end

  it "filters job token from sanitized compose configuration" do
    runner = described_class.new(run: run, internal_api_url: internal_api_url, command: command,
                                 proxy_config: proxy_config)
    encrypted_token = YAML.safe_load(runner.send(:compose_conf)).dig(
      "services", "updater", "environment", "ENCRYPTED_DEPENDABOT_JOB_TOKEN"
    )

    expect(EncryptHelper.decrypt_deterministic(encrypted_token)).to eq("job-token")
    expect(runner.send(:sanitized_compose_conf)).to include("ENCRYPTED_DEPENDABOT_JOB_TOKEN: [FILTERED]")
    expect(runner.send(:sanitized_compose_conf)).not_to include(encrypted_token)
    expect(runner.send(:sanitized_compose_conf)).not_to include("job-token")
  end

  context "with custom ssl cert file" do
    let(:cert_file) { Tempfile.create.path.tap { |path| File.write(path, "cert content") } }

    after { File.unlink(cert_file) }

    it "passes custom cert to proxy service" do
      expect { create_container }.to output(/command output/).to_stdout

      expect(stdin).to have_received(:write).with(kind_of(String)).at_least(:once) do |yaml|
        proxy_custom_cert = YAML.safe_load(yaml).dig("services", "proxy", "environment", "PROXY_CUSTOM_CA_CERT")
        expect(Base64.strict_decode64(proxy_custom_cert)).to eq("cert content")
      end
    end
  end

  context "when compose down fails" do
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
