# frozen_string_literal: true

describe Container::Orchestrator do
  subject(:orchestrate) do
    described_class.call(
      project: project,
      package_ecosystem: package_ecosystem,
      task_name: task_name,
      task_args: task_args
    )
  end

  let(:project_name) { "test-project" }
  let(:package_ecosystem) { "bundler" }
  let(:task_name) { "update" }
  let(:task_args) { ["arg1"] }
  let(:gitlab_access_token) { "glpat-test-token" }
  let(:configuration) { instance_double(Configuration, allowed_registries: registries, registries: raw_registries) }
  let(:project) do
    instance_double(Project, name: project_name, gitlab_access_token: gitlab_access_token, configuration: configuration)
  end
  let(:registries) { [] }
  let(:raw_registries) { Registries.new({}) }

  let(:base_args) do
    {
      project_name: project_name,
      package_ecosystem: package_ecosystem,
      task_name: task_name,
      task_args: task_args
    }
  end

  context "with compose deployment" do
    around do |example|
      with_env("SETTINGS__DEPLOY_MODE" => "compose") { example.run }
    end

    before do
      allow(Container::Compose::Runner).to receive(:call)
    end

    context "without credential proxy" do
      before do
        allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(false)
      end

      it "delegates to Compose::Runner" do
        orchestrate

        expect(Container::Compose::Runner).to have_received(:call).with(**base_args)
      end
    end

    context "with credential proxy enabled" do
      let(:proxy_config) { instance_double(Dependabot::Proxy::Config, ca_cert_base64: "Y2VydA==") }
      let(:credentials) { [instance_double(Dependabot::Credential)] }

      before do
        allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(true)
        allow(SecureRandom).to receive(:alphanumeric).with(12).and_return("abc123def456")
        allow(Credentials).to receive(:call).and_return(credentials)
        allow(Dependabot::Proxy::Context).to receive(:call).and_return(proxy_config)
        allow(Dependabot::Proxy::Compose::Orchestrator).to receive(:call).and_yield("http://proxy-bundler-abc123def456:1080")
      end

      it "wraps runner with proxy orchestrator" do
        orchestrate

        expect(Dependabot::Proxy::Compose::Orchestrator).to have_received(:call).with(
          proxy_config: proxy_config,
          container_name: "proxy-bundler-abc123def456",
          network_name: "dependabot-proxy-abc123def456"
        )
      end

      it "builds proxy context with full credentials" do
        orchestrate

        expect(Credentials).to have_received(:call).with(gitlab_access_token, with_secrets: true)
        expect(Dependabot::Proxy::Context).to have_received(:call).with(
          credentials: credentials,
          registries: registries,
          cert_file: nil
        )
      end

      it "passes deny_vars and extra_vars to runner" do
        orchestrate

        expect(Container::Compose::Runner).to have_received(:call).with(
          **base_args,
          deny_vars: %w[
            SETTINGS__GITLAB_ACCESS_TOKEN
            SETTINGS__GITHUB_ACCESS_TOKEN
            SETTINGS__GITLAB_AUTH_TOKEN
            SSL_CERT_FILE
          ],
          extra_vars: {
            "http_proxy" => "http://proxy-bundler-abc123def456:1080",
            "https_proxy" => "http://proxy-bundler-abc123def456:1080",
            "PROXY_CA_CERT" => "Y2VydA=="
          }
        )
      end

      context "with registry secret env vars" do
        let(:raw_registries) do
          Registries.new({ "npm" => { "type" => "npm_registry", "token" => "${{NPM_TOKEN}}" } })
        end

        it "includes registry env vars in deny_vars" do
          orchestrate

          expect(Container::Compose::Runner).to have_received(:call).with(
            hash_including(
              deny_vars: contain_exactly(
                "SETTINGS__GITLAB_ACCESS_TOKEN",
                "SETTINGS__GITHUB_ACCESS_TOKEN",
                "SETTINGS__GITLAB_AUTH_TOKEN",
                "NPM_TOKEN",
                "SSL_CERT_FILE"
              )
            )
          )
        end
      end

      context "with SSL_CERT_FILE set" do
        around do |example|
          with_env(
            "SETTINGS__DEPLOY_MODE" => "compose",
            "SSL_CERT_FILE" => "/custom/cert.pem"
          ) { example.run }
        end

        it "passes cert_file to proxy context" do
          orchestrate

          expect(Dependabot::Proxy::Context).to have_received(:call).with(
            credentials: credentials,
            registries: registries,
            cert_file: "/custom/cert.pem"
          )
        end
      end
    end
  end

  context "with kubernetes deployment" do
    around do |example|
      with_env("SETTINGS__DEPLOY_MODE" => "k8s") { example.run }
    end

    before do
      allow(UpdaterConfig).to receive(:updater_template_path).and_return("k8s-template.yml")
    end

    it "raises unsupported error" do
      expect { orchestrate }.to raise_error(RuntimeError, "Kubernetes deployment is not yet supported")
    end
  end

  context "with test deployment" do
    around do |example|
      with_env("SETTINGS__DEPLOY_MODE" => "test") { example.run }
    end

    before do
      allow(Container::Rake::Runner).to receive(:call)
    end

    it "delegates to Rake::Runner" do
      orchestrate

      expect(Container::Rake::Runner).to have_received(:call).with(**base_args)
    end
  end

  context "with unsupported deploy mode" do
    it "raises error" do
      expect { with_env("SETTINGS__DEPLOY_MODE" => "invalid") { orchestrate } }
        .to raise_error(RuntimeError, /Unsupported deploy mode/)
    end
  end
end
