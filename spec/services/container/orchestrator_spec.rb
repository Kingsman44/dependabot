# frozen_string_literal: true

describe Container::Orchestrator do
  subject(:orchestrate) { described_class.call(run: run) }

  let(:run_id) { 123 }
  let(:run) { instance_double(Update::Run, id: run_id, job_token: "job-token", job: update_job) }
  let(:update_job) do
    instance_double(
      Update::Job,
      project: project,
      package_ecosystem: package_ecosystem,
      directory: directory,
      name: config_name
    )
  end
  let(:project_name) { "test-project" }
  let(:package_ecosystem) { "bundler" }
  let(:gitlab_access_token) { "glpat-test-token" }
  let(:directory) { "/" }
  let(:config_name) { "default" }
  let(:expected_api_url) { "#{AppConfig.internal_api_url}/api/internal" }

  let(:configuration) do
    instance_double(
      Configuration,
      allowed_registries: registries,
      registries: raw_registries,
      entries: configuration_entries
    )
  end

  let(:project) do
    instance_double(
      Project, name: project_name, gitlab_access_token: gitlab_access_token, configuration: configuration
    )
  end

  let(:configuration_entries) { [{ registries: "*" }] }
  let(:registries) { [] }
  let(:raw_registries) { Registries.new({}) }

  let(:base_args) do
    {
      run: run,
      internal_api_url: expected_api_url,
      command: "update_files"
    }
  end

  context "with compose deployment" do
    let(:secret_args) do
      {
        secret_env_vars: %w[
          SETTINGS__GITLAB_ACCESS_TOKEN
          SETTINGS__GITHUB_ACCESS_TOKEN
          SETTINGS__GITLAB_AUTH_TOKEN
        ]
      }
    end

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

      it "delegates to Compose::Runner with the run" do
        orchestrate

        expect(Container::Compose::Runner).to have_received(:call).with(**base_args, **secret_args)
      end
    end

    context "with credential proxy enabled" do
      let(:proxy_config) { instance_double(Dependabot::Proxy::Config) }
      let(:credentials) { [instance_double(Dependabot::Credential)] }

      before do
        allow(UpdaterConfig).to receive(:credential_proxy_enabled?).and_return(true)
        allow(Credentials).to receive(:call).and_return(credentials)
        allow(Dependabot::Proxy::Context).to receive(:call).and_return(proxy_config)
      end

      it "passes proxy_config to Compose::Runner" do
        orchestrate

        expect(Container::Compose::Runner).to have_received(:call).with(
          **base_args,
          **secret_args,
          proxy_config: proxy_config
        )
      end

      it "builds proxy context with correct credentials" do
        orchestrate

        expect(Credentials).to have_received(:call).with(gitlab_access_token, metadata: false)
        expect(configuration).to have_received(:entries).with(
          package_ecosystem: package_ecosystem, directory: directory, name: config_name
        )
        expect(configuration).to have_received(:allowed_registries).with("*", metadata: false)
        expect(Dependabot::Proxy::Context).to have_received(:call).with(
          credentials: credentials,
          registries: registries
        )
      end

      context "with registry secret env vars" do
        let(:configuration_entries) { [{ registries: "npm" }, { registries: "docker" }] }
        let(:raw_registries) do
          Registries.new({ "npm" => { "type" => "npm_registry", "token" => "${{NPM_TOKEN}}" } })
        end

        it "includes registry env vars in secret_env_vars" do
          orchestrate

          expect(configuration).to have_received(:allowed_registries).with(%w[npm docker], metadata: false)
          expect(Container::Compose::Runner).to have_received(:call).with(
            hash_including(
              secret_env_vars: contain_exactly(
                "SETTINGS__GITLAB_ACCESS_TOKEN",
                "SETTINGS__GITHUB_ACCESS_TOKEN",
                "SETTINGS__GITLAB_AUTH_TOKEN",
                "NPM_TOKEN"
              )
            )
          )
        end
      end
    end
  end

  context "with kubernetes deployment" do
    let(:proxy_config) { instance_double(Dependabot::Proxy::Config) }
    let(:credentials) { [instance_double(Dependabot::Credential)] }

    around do |example|
      with_env("SETTINGS__DEPLOY_MODE" => "k8s") { example.run }
    end

    before do
      allow(Container::Kubernetes::Runner).to receive(:call)
      allow(Credentials).to receive(:call).and_return(credentials)
      allow(Dependabot::Proxy::Context).to receive(:call).and_return(proxy_config)
    end

    it "delegates to Kubernetes::Runner with the run and proxy config" do
      orchestrate

      expect(Container::Kubernetes::Runner).to have_received(:call).with(**base_args, proxy_config: proxy_config)
    end
  end

  context "with unsupported deploy mode" do
    it "raises error" do
      expect { with_env("SETTINGS__DEPLOY_MODE" => "invalid") { orchestrate } }
        .to raise_error(RuntimeError, /Unsupported deploy mode/)
    end
  end
end
