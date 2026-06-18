# frozen_string_literal: true

describe Standalone::ProxyConfigWriter, :standalone do
  subject(:proxy_config) { described_class.call(run_id: run.id) }

  let(:project) { Project.create!(name: "group/project") }
  let(:job) { create(:update_job, project: project, package_ecosystem: "bundler", directory: "/", name: "main") }
  let(:run) { create(:update_run, :running, id: 123, job: job) }
  let(:parsed_config) { JSON.parse(File.read(Standalone::ProxyConfigWriter::CONFIG_PATH)) }
  let(:credentials) { parsed_config.fetch("all_credentials") }
  let(:configuration) { build(:configuration, project_name: project.name, config_yaml: config_yaml) }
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
    with_env("NPM_TOKEN" => "registry-secret", "SETTINGS__GITLAB_ACCESS_TOKEN" => "glpat-standalone") do
      example.run
    end
  end

  before do
    Standalone::Database.reset!
    FileUtils.rm_rf("/tmp/dependabot")
    project.create_configuration!(updates: configuration.updates, registries: configuration.registries.registries)
  end

  after do
    FileUtils.rm_rf("/tmp/dependabot")
    Standalone::Database.cleanup!
  end

  it "writes proxy artifacts", :aggregate_failures do
    proxy_config

    expect(File.file?(Standalone::ProxyConfigWriter::CONFIG_PATH)).to be(true)
    expect(File.file?(Standalone::ProxyConfigWriter::CA_CERT_PATH)).to be(true)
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

  it "does not write proxy config to updater input root" do
    proxy_config

    expect(File.exist?("/tmp/dependabot/config.json")).to be(false)
  end
end
