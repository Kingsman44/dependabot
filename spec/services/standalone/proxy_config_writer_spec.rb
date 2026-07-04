# frozen_string_literal: true

describe Standalone::ProxyConfigWriter, :standalone do
  subject(:proxy_config) { described_class.call(run_id: run.id) }

  let(:project) { create(:project, config_yaml: config_yaml, jobs_enabled: false) }
  let(:job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/", name: "main") }
  let(:run) { create(:update_run, :running, job: job) }
  let(:parsed_config) { JSON.parse(File.read(UpdaterConfig.proxy_config_path)) }
  let(:credentials) { parsed_config.fetch("all_credentials") }

  let(:env) do
    {
      "NPM_TOKEN" => "registry-secret",
      "SETTINGS__GITLAB_ACCESS_TOKEN" => "glpat-standalone",
      "SETTINGS__PROXY_CA_CERT_PATH" => "/tmp/dependabot/proxy/ca.crt"
    }
  end
  let(:config_yaml) do
    <<~YAML
      version: 2
      registries:
        npm:
          type: npm-registry
          url: https://npm.pkg.github.com
          token: ${{NPM_TOKEN}}
      updates:
        - package-ecosystem: bundler
          directory: "/"
          name: main
          registries:
            - npm
          schedule:
            interval: weekly
    YAML
  end

  around do |example|
    FileUtils.rm_rf("/tmp/dependabot/proxy")

    with_env(env) do
      example.run
    end
  end

  it "writes proxy artifacts", :aggregate_failures do
    proxy_config

    expect(File.file?(UpdaterConfig.proxy_config_path)).to be(true)
    expect(File.file?(UpdaterConfig.proxy_ca_cert_path)).to be(true)
  end

  it "writes credentials and CA config", :aggregate_failures do
    proxy_config

    expect(parsed_config).to have_key("all_credentials")
    expect(parsed_config).to have_key("ca")
  end

  it "resolves credentials from environment", :aggregate_failures do
    proxy_config

    expect(credentials).to include(include("password" => "glpat-standalone"))
    expect(credentials).to include(include("type" => "npm_registry", "token" => "registry-secret"))
  end
end
