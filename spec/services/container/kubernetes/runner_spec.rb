# frozen_string_literal: true

describe Container::Kubernetes::Runner do
  describe "#call" do
    let(:runner) do
      described_class.new(
        run: run,
        internal_api_url: internal_api_url,
        command: command
      )
    end

    let(:run) { instance_double(Update::Run, id: 123, job_token: "job-token", job: update_job) }
    let(:update_job) { instance_double(Update::Job, package_ecosystem: package_ecosystem, project: project) }
    let(:project) { instance_double(Project, name: project_name) }
    let(:internal_api_url) { "http://localhost:3000/api/internal" }
    let(:pod_name) { "runner-#{sha}-#{sha}" }
    let(:sha) { "123" }
    let(:project_name) { "project-name" }
    let(:package_ecosystem) { "bundler" }
    let(:namespace) { "namespace" }
    let(:updater_template_path) { "/updater-template.yaml" }
    let(:result) { "Succeeded" }
    let(:command) { "update_files" }
    let(:merge_request_timeout) { "90" }
    let(:env) do
      {
        "SETTINGS__DEPLOY_MODE" => "k8s",
        "SETTINGS__UPDATER_TEMPLATE_PATH" => updater_template_path,
        "SETTINGS__MERGE_REQUEST_TIMEOUT" => merge_request_timeout
      }
    end

    # rubocop:disable RSpec/VerifiedDoubles
    let(:client) do
      double(
        Container::Kubernetes::Client,
        create_pod: pod,
        get_pod_log: nil,
        delete_pod: nil
      )
    end

    let(:pod) { double("pod") }
    # rubocop:enable RSpec/VerifiedDoubles

    let(:pod_yml) do
      <<~YML
        ---
        metadata:
          name: runner-%<name_sha>s
          namespace: #{namespace}
        spec:
          containers:
            - image: image/%<package_ecosystem>s
              args:
                - "%<command>s"
              env:
                - name: DEPENDABOT_JOB_ID
                  value: "%<dependabot_job_id>s"
                - name: ENCRYPTED_DEPENDABOT_JOB_TOKEN
                  value: "%<dependabot_job_token>s"
                - name: DEPENDABOT_API_URL
                  value: "%<dependabot_api_url>s"
                - name: DEPENDABOT_JOB_PATH
                  value: "%<dependabot_job_path>s"
                - name: DEPENDABOT_PULL_REQUEST_TIMEOUT
                  value: "%<dependabot_merge_request_timeout>s"
      YML
    end

    let(:updater_env) do
      [
        { name: "DEPENDABOT_JOB_ID", value: "123" },
        { name: "ENCRYPTED_DEPENDABOT_JOB_TOKEN", value: kind_of(String) },
        { name: "DEPENDABOT_API_URL", value: internal_api_url },
        { name: "DEPENDABOT_JOB_PATH", value: "/tmp/dependabot/job.json" },
        { name: "DEPENDABOT_PULL_REQUEST_TIMEOUT", value: merge_request_timeout }
      ]
    end

    let(:pod_hash) do
      {
        metadata: {
          name: pod_name,
          namespace: namespace,
          labels: { package_ecosystem: package_ecosystem, project_name: project_name }
        },
        spec: { containers: [{ image: "image/#{package_ecosystem}", args: [command], env: updater_env }] }
      }
    end

    before do
      allow(File).to receive(:read).and_call_original
      allow(File).to receive(:read).with(updater_template_path).and_return(pod_yml)
      allow(Container::Kubernetes::Client).to receive(:new).and_return(client)
      allow(SecureRandom).to receive(:alphanumeric).and_return(sha)

      allow(runner).to receive(:sleep)
      allow(pod).to receive_message_chain("status.phase").and_return("Pending", "Running", "Running", result) # rubocop:disable RSpec/MessageChain
      allow(client).to receive(:get_pod).with(pod_name, namespace).and_return(pod)
      allow($stdout).to receive(:puts)
    end

    around do |example|
      with_env(env) { example.run }
    end

    context "with successful update" do
      it "finishes update and removes container", :aggregate_failures do
        runner.call

        expect(client).to have_received(:create_pod) { |arg| expect(arg.to_h).to match(pod_hash) }
        expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "updater")
        expect(client).to have_received(:delete_pod)
      end
    end

    context "with an OIDC credential deadline" do
      let(:credential_deadline) { 5000.0 }
      let(:runner) do
        described_class.new(
          run: run,
          internal_api_url: internal_api_url,
          command: command,
          credential_deadline_monotonic: credential_deadline
        )
      end

      it "bounds the updater pod lifetime to the remaining lease budget" do
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
        runner.send(:credential_deadline).begin!

        expect(runner.send(:resource_hash).dig(:spec, :activeDeadlineSeconds)).to eq(2880)
      end

      it "bounds authenticated execution after startup" do
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0, 150.0)
        runner.send(:credential_deadline).begin!
        runner.send(:credential_deadline).updater_started!

        expect(runner.send(:credential_deadline).remaining).to eq(2700)
      end

      it "deletes the updater pod even when container deletion is disabled" do
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
        allow(UpdaterConfig).to receive(:delete_updater_container?).and_return(false)

        runner.call

        expect(client).to have_received(:delete_pod)
      end

      it "reports a failure to delete an OIDC updater pod" do
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
        allow(client).to receive(:delete_pod).and_raise(StandardError, "delete failed")

        expect { runner.call }.to raise_error(Container::Failure, /Failed to clean up updater pod/)
      end

      it "does not delete a pod when creation fails" do
        allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
        allow(client).to receive(:create_pod).and_raise(StandardError, "create failed")

        expect { runner.call }.to raise_error(StandardError, "create failed")
        expect(client).not_to have_received(:delete_pod)
      end

      context "when the updater fails" do
        let(:result) { "Failed" }

        it "deletes the updater pod before collecting logs even if deletion is disabled" do
          allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)
          allow(UpdaterConfig).to receive(:delete_updater_container?).and_return(false)

          expect { runner.call }.to raise_error(Container::Failure, /did not finish successfully/)
          expect(client).to have_received(:delete_pod).ordered
          expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "updater").ordered
        end
      end

      context "when preparation consumes the startup budget" do
        let(:credential_deadline) { 200.0 }

        it "refuses to create an updater pod" do
          allow(Process).to receive(:clock_gettime).with(Process::CLOCK_MONOTONIC).and_return(100.0)

          expect { runner.send(:credential_deadline).begin! }
            .to raise_error(Container::TimeoutFailure, /budget was consumed/)
        end
      end
    end

    context "with a custom merge request timeout" do
      let(:merge_request_timeout) { "1200" }

      it "passes the timeout to the updater pod" do
        runner.call

        expect(client).to have_received(:create_pod) { |arg| expect(arg.to_h).to match(pod_hash) }
      end
    end

    it "filters job token from sanitized pod template" do
      expect(runner.send(:sanitized_updater_template)).to include("value: \"[FILTERED]\"")
      expect(runner.send(:sanitized_updater_template)).not_to include("ENCRYPTED_DEPENDABOT_JOB_TOKEN: job-token")
      expect(runner.send(:sanitized_updater_template)).not_to include("name: DEPENDABOT_JOB_TOKEN")
    end

    context "with updater log output" do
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
        allow(client).to receive(:get_pod_log)
          .with(pod_name, namespace, container: "updater")
          .and_return(<<~OUTPUT)
            2026/06/10 07:12:27.000 INFO <job_1> Updater message
            multiline message
            2026/06/10 07:12:28.000 INFO Results:
            +---------------------------------------------+
            |     Changes to Dependabot Pull Requests     |
            +---------+-----------------------------------+
            | created | rails ( from 7.0.0 to 7.1.0 )     |
            +---------+-----------------------------------+
            Dependabot encountered '1' error(s) during execution.
            +-----------------+
            |      Errors     |
            +-----------------+
            | unknown_error   |
            +-----------------+
            [2026-06-11 14:46:45.000] INFO -- Worker message
          OUTPUT

        Current.reset
        Current.job_labels = ["dep_update"]
      end

      it "formats fetched updater logs" do
        expect { runner.call }.to output(<<~MSG).to_stdout
          [2026-06-10 07:12:27.000] INFO  -- [dep_update] Updater message
          multiline message
          [2026-06-11 14:46:45.000] INFO  -- [dep_update] Worker message
        MSG

        expect(Current.update_logs).to include(*update_logs)
        messages = Current.update_logs.pluck(:message).join
        expect(messages).not_to include("Results:", "Changes to Dependabot Pull Requests", "unknown_error")
      end
    end

    context "with unsuccessful update", :aggregate_failures do
      let(:result) { "Failed" }

      it "raises Container::Failure", :aggregate_failures do
        expect { runner.call }.to raise_error(Container::Failure, <<~ERR)
          Updater pod did not finish successfully.
          Expected pod phase to be 'Succeeded', got: '#{result}'
        ERR
        expect(client).to have_received(:delete_pod)
      end
    end

    context "with option delete_updater_container=false" do
      before do
        allow(UpdaterConfig).to receive(:delete_updater_container?).and_return(false)
      end

      it "does not raise a cleanup failure for a non-OIDC updater" do
        allow(client).to receive(:delete_pod).and_raise(StandardError, "delete failed")

        expect { runner.call }.not_to raise_error
      end

      it "skips pod deletion" do
        runner.call

        expect(client).not_to have_received(:delete_pod)
      end
    end

    context "with too long project name (64+ characters)" do
      let(:project_name) { "infra/aws-1234567890123456789012345/aws-1234567890123456789012345-terraform" }
      let(:truncated_project_name) { "infra_aws-1234567890123456789012345_aws-12345678901234567890123" }

      let(:pod_hash) do
        {
          metadata: {
            name: pod_name,
            namespace: namespace,
            labels: { package_ecosystem: package_ecosystem, project_name: truncated_project_name }
          },
          spec: { containers: [{ image: "image/#{package_ecosystem}", args: [command], env: updater_env }] }
        }
      end

      it "finishes update and removes container", :aggregate_failures do
        runner.call

        expect(client).to have_received(:create_pod) { |arg| expect(arg.to_h).to match(pod_hash) }
        expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "updater")
        expect(client).to have_received(:delete_pod)
      end
    end

    context "with credential proxy enabled" do
      let(:proxy_config) do
        Dependabot::Proxy::Config.new(
          ca_cert: "test-ca-cert",
          ca_key: "test-ca-key",
          config_json: '{"all_credentials":[]}'
        )
      end

      let(:runner) do
        described_class.new(
          run: run,
          internal_api_url: internal_api_url,
          command: command,
          proxy_config: proxy_config
        )
      end

      let(:merge_request_timeout) { "1200" }
      let(:proxy_image) { "ghcr.io/dependabot-gitlab/dependabot-proxy:latest" }
      let(:github_access_token) { "ghp_test123" }

      let(:pod_yml) do
        <<~YML
          ---
          metadata:
            name: runner-%<name_sha>s
            namespace: #{namespace}
          spec:
            containers:
              - name: updater
                image: image/%<package_ecosystem>s
                args:
                  - "%<command>s"
                env:
                  - name: DEPENDABOT_JOB_ID
                    value: "%<dependabot_job_id>s"
                  - name: ENCRYPTED_DEPENDABOT_JOB_TOKEN
                    value: "%<dependabot_job_token>s"
                  - name: DEPENDABOT_API_URL
                    value: "%<dependabot_api_url>s"
                  - name: DEPENDABOT_JOB_PATH
                    value: "%<dependabot_job_path>s"
                  - name: DEPENDABOT_PULL_REQUEST_TIMEOUT
                    value: "%<dependabot_merge_request_timeout>s"
                  - name: http_proxy
                    value: "http://localhost:1080"
                  - name: PROXY_CA_CERT
                    value: "%<proxy_ca_cert>s"
                  - name: SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED
                    value: "%<github_access_token_configured>s"
              - name: proxy
                image: "%<proxy_image>s"
                env:
                  - name: PROXY_CONFIG
                    value: "%<proxy_config>s"
        YML
      end

      let(:pod_hash) do
        {
          metadata: {
            name: pod_name,
            namespace: namespace,
            labels: { package_ecosystem: package_ecosystem, project_name: project_name }
          },
          spec: {
            containers: [
              {
                name: "updater",
                image: "image/#{package_ecosystem}",
                args: [command],
                env: [
                  *updater_env,
                  { name: "http_proxy", value: "http://localhost:1080" },
                  { name: "PROXY_CA_CERT", value: Base64.strict_encode64("test-ca-cert") },
                  { name: "SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED", value: github_access_token_configured }
                ]
              },
              {
                name: "proxy",
                image: proxy_image,
                env: [{ name: "PROXY_CONFIG", value: Base64.strict_encode64('{"all_credentials":[]}') }]
              }
            ]
          }
        }
      end

      let(:env) do
        {
          "SETTINGS__DEPLOY_MODE" => "k8s",
          "SETTINGS__UPDATER_TEMPLATE_PATH" => updater_template_path,
          "SETTINGS__CREDENTIAL_PROXY_ENABLED" => "true",
          "SETTINGS__MERGE_REQUEST_TIMEOUT" => merge_request_timeout
        }
      end

      before do
        allow(UpdaterConfig).to receive_messages(proxy_image: proxy_image, print_proxy_logs: false)
        allow(CredentialsConfig).to receive(:github_access_token).and_return(github_access_token)
      end

      context "when github access token is configured" do
        let(:github_access_token_configured) { "true" }

        it "creates pod with proxy sidecar and configured flag", :aggregate_failures do
          runner.call

          expect(client).to have_received(:create_pod) do |arg|
            pod = arg.to_h
            updater_env = pod.dig(:spec, :containers, 0, :env)
            proxy_env = pod.dig(:spec, :containers, 1, :env)

            proxy_config_val = proxy_env.find { |e| e[:name] == "PROXY_CONFIG" }[:value]
            expect(EncryptHelper.decrypt_deterministic(proxy_config_val)).to eq('{"all_credentials":[]}')

            ca_cert_val = updater_env.find { |e| e[:name] == "PROXY_CA_CERT" }[:value]
            expect(EncryptHelper.decrypt_deterministic(ca_cert_val)).to eq("test-ca-cert")

            token_flag = updater_env.find { |e| e[:name] == "SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED" }[:value]
            expect(token_flag).to eq("true")
          end
          expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "updater")
          expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "proxy")
          expect(client).to have_received(:delete_pod)
        end
      end

      context "when github access token is not configured" do
        let(:github_access_token) { nil }
        let(:github_access_token_configured) { "false" }

        it "creates pod with proxy sidecar and unconfigured flag", :aggregate_failures do
          runner.call

          expect(client).to have_received(:create_pod) do |arg|
            token_flag = arg.to_h
                            .dig(:spec, :containers, 0, :env)
                            .find { |e| e[:name] == "SETTINGS__GITHUB_ACCESS_TOKEN_CONFIGURED" }[:value]
            expect(token_flag).to eq("false")
          end
          expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "updater")
          expect(client).to have_received(:get_pod_log).with(pod_name, namespace, container: "proxy")
          expect(client).to have_received(:delete_pod)
        end
      end
    end
  end

  describe ".normalize_label" do
    subject(:normalized_label) { described_class.normalize_label(str) }

    context "with simple case" do
      let(:str) { "namespace/project" }

      it { is_expected.to eq "namespace_project" }
    end

    context "with too long string (64+ characters)" do
      let(:str) { "infra/aws-1234567890123456789012345/aws-1234567890123456789012345-terraform" }

      it "label must be no more than 63 characters" do
        expect(normalized_label).to eq "infra_aws-1234567890123456789012345_aws-12345678901234567890123"
      end

      context "with truncated strings ending with _ or -" do
        let(:str) { "infra/aws-1234567890123456789012345678901/aws-1234567890123456-12345678901234-terraform" }

        it "label must end with an alphanumeric character" do
          expect(normalized_label).to eq "infra_aws-1234567890123456789012345678901_aws-1234567890123456"
        end
      end
    end
  end
end
