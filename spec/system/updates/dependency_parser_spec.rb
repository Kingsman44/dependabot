# frozen_string_literal: true

RSpec.describe "dependency parser", :system, type: :request do
  include_context "with system helper"

  let(:project) { create(:project, config_yaml: config_yaml, namespace: "root") }
  let(:project_name) { project.name }
  let(:repo_contents_path) { Dir.mktmpdir }
  let(:config_entry) { project.configuration.entry(package_ecosystem: "bundler", directory: "/") }
  let(:credentials) { Credentials.call(project.gitlab_access_token, with_secrets: true) }
  let(:config_yaml) do
    <<~YAML
      version: 2
      updates:
        - package-ecosystem: bundler
          directory: "/"
          schedule:
            interval: daily
    YAML
  end

  before { prepare_git_repo }

  after { FileUtils.rm_rf(repo_contents_path) }

  it "parses dependency names from fetched dependency files", :aggregate_failures do
    snapshot = parsed_snapshot

    expect(snapshot.dependency_names).to include("faker", "nokogiri", "rspec-retry", "rubocop")
    expect(snapshot.entries.first.fetch(:files).map(&:name)).to contain_exactly("Gemfile", "Gemfile.lock")
  end

  it "filters advisories through the fetch, parse, and version check flow" do
    affected_nokogiri = build(:vulnerability, package: "nokogiri", vulnerable_version_range: ["< 1.13.4"])
    old_nokogiri = build(:vulnerability, package: "nokogiri", vulnerable_version_range: ["< 1.0.0"])
    rails = build(:vulnerability, package: "rails")

    expect(filtered_vulnerabilities([affected_nokogiri, old_nokogiri, rails])).to contain_exactly(affected_nokogiri)
  end

  def parsed_snapshot
    Dependabot::Files::Parser.call(
      multi_dir_file_fetcher: file_fetcher,
      repo_contents_path: repo_contents_path,
      config_entry: config_entry,
      credentials: credentials
    )
  end

  def file_fetcher
    Dependabot::Files::Fetcher.call(
      project_name: project.name,
      config_entry: config_entry,
      credentials: credentials,
      repo_contents_path: repo_contents_path,
      directories: ["/"]
    )
  end

  def filtered_vulnerabilities(vulnerabilities)
    Dependabot::Job::SecurityAdvisoryFilter.call(
      context: filter_context,
      vulnerabilities: vulnerabilities,
      repo_contents_path: repo_contents_path
    )
  end

  def filter_context
    instance_double(
      Dependabot::Job::Context::Service,
      project: project,
      config_entry: config_entry,
      credentials: credentials,
      directories: ["/"],
      dependency_names: []
    )
  end
end
