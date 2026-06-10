# frozen_string_literal: true

RSpec.describe Dependabot::Job::SecurityAdvisoryFilter do
  subject(:filtered_vulnerabilities) do
    described_class.call(context: context, vulnerabilities: vulnerabilities, repo_contents_path: repo_contents_path)
  end

  let(:context) do
    instance_double(
      Dependabot::Job::Context::Service,
      project: project,
      config_entry: config_entry,
      credentials: credentials,
      directories: directories,
      dependency_names: requested_dependency_names
    )
  end
  let(:project) { instance_double(Project, name: "namespace/project") }
  let(:config_entry) { { package_ecosystem: package_ecosystem, package_manager: package_manager } }
  let(:package_ecosystem) { "bundler" }
  let(:package_manager) { "bundler" }
  let(:credentials) { [] }
  let(:directories) { ["/"] }
  let(:requested_dependency_names) { [] }
  let(:repo_contents_path) { "/tmp/dependabot/repo-contents" }
  let(:vulnerabilities) { [rails_vulnerability, rack_vulnerability] }
  let(:rails_vulnerability) { build(:vulnerability, package: "rails") }
  let(:rack_vulnerability) { build(:vulnerability, package: "rack") }
  let(:file_fetcher) { instance_double(Dependabot::MultiDirFileFetcher) }
  let(:snapshot) { instance_double(Dependabot::DependencySnapshot, dependency_names: parsed_dependency_names) }
  let(:parsed_dependency_names) { ["rails"] }

  before do
    allow(Dependabot::Files::Fetcher).to receive(:call).and_return(file_fetcher)
    allow(Dependabot::Files::Parser).to receive(:call).and_return(snapshot)
  end

  it "keeps only advisories for parsed dependency names" do
    expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability)
  end

  context "with explicitly requested dependency names" do
    let(:parsed_dependency_names) { [] }
    let(:requested_dependency_names) { ["rack"] }

    it "keeps advisories for requested dependencies" do
      expect(filtered_vulnerabilities).to contain_exactly(rack_vulnerability)
    end
  end

  context "when parsing fails" do
    before do
      allow(Dependabot::Files::Parser).to receive(:call).and_raise(Dependabot::DependencyFileNotParseable, "bad file")
    end

    it "returns unfiltered advisories" do
      expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability, rack_vulnerability)
    end
  end

  context "with nuget" do
    let(:package_ecosystem) { "nuget" }
    let(:package_manager) { "nuget" }

    it "returns unfiltered advisories", :aggregate_failures do
      expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability, rack_vulnerability)
      expect(Dependabot::Files::Fetcher).not_to have_received(:call)
      expect(Dependabot::Files::Parser).not_to have_received(:call)
    end
  end
end
