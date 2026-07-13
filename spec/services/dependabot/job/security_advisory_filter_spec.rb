# frozen_string_literal: true

RSpec.describe Dependabot::Job::SecurityAdvisoryFilter do
  subject(:filtered_vulnerabilities) { filter.call }

  let(:filter) do
    described_class.new(
      context: context,
      vulnerabilities: vulnerabilities,
      repo_contents_path: repo_contents_path
    )
  end

  let(:context) do
    instance_double(
      Dependabot::Job::Context,
      project: project,
      config_entry: config_entry,
      credentials: credentials,
      directories: directories,
      dependency_names: requested_dependency_names,
      security_updates_only?: security_updates_only
    )
  end
  let(:project) { instance_double(Project, name: "namespace/project") }
  let(:config_entry) { { package_ecosystem: package_ecosystem, package_manager: package_manager } }
  let(:package_ecosystem) { "bundler" }
  let(:package_manager) { "bundler" }
  let(:credentials) { [] }
  let(:directories) { ["/"] }
  let(:requested_dependency_names) { [] }
  let(:security_updates_only) { false }
  let(:repo_contents_path) { "/tmp/dependabot/repo-contents" }
  let(:vulnerabilities) { [rails_vulnerability, rack_vulnerability] }
  let(:rails_vulnerability) { build(:vulnerability, package: "rails", vulnerable_version_range: ["< 2.0.0"]) }
  let(:rack_vulnerability) { build(:vulnerability, package: "rack", vulnerable_version_range: ["< 2.0.0"]) }
  let(:file_fetcher) { instance_double(Dependabot::MultiDirFileFetcher) }
  let(:snapshot) { Dependabot::DependencySnapshot.new(entries: [{ name: "/", files: [], dependencies: dependencies }]) }
  let(:dependencies) { [dependency("rails", "1.0.0")] }
  let(:process_status) { instance_double(Process::Status, success?: true) }
  let(:wait_thread) { instance_double(Thread, value: process_status) }

  before do
    allow(Dependabot::Files::Fetcher).to receive(:call).and_return(file_fetcher)
    allow(Dependabot::Files::Parser).to receive(:call).and_return(snapshot)
    allow(Open3).to receive(:popen3) do |*_cmd, &block|
      block.call(StringIO.new, StringIO.new, StringIO.new, wait_thread)
    end
  end

  it "keeps only advisories for affected parsed dependencies" do
    expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability)
  end

  it "cleans repo contents after fetching dependencies" do
    filtered_vulnerabilities

    expect_cleanup
  end

  context "with the same dependency name in affected and unaffected ranges" do
    let(:vulnerabilities) { [affected_vulnerability, unaffected_vulnerability] }
    let(:dependencies) { [dependency("nokogiri", "1.12.5")] }
    let(:affected_vulnerability) do
      build(:vulnerability, package: "nokogiri", vulnerable_version_range: ["< 1.13.4"])
    end
    let(:unaffected_vulnerability) do
      build(:vulnerability, package: "nokogiri", vulnerable_version_range: ["< 1.0.0"])
    end

    it "drops advisories that do not affect the parsed version" do
      expect(filtered_vulnerabilities).to contain_exactly(affected_vulnerability)
    end
  end

  context "with Python extras" do
    let(:package_ecosystem) { "uv" }
    let(:package_manager) { "uv" }
    let(:vulnerabilities) { [build(:vulnerability, package: "requests")] }
    let(:dependencies) { [dependency("requests[socks]", nil)] }

    it "matches extras when the package manager maps to the PIP advisory ecosystem" do
      expect(filtered_vulnerabilities.map(&:package)).to contain_exactly("requests")
    end
  end

  context "with non-Python bracketed names" do
    let(:package_ecosystem) { "npm" }
    let(:package_manager) { Dependabot::NpmAndYarn::ECOSYSTEM }
    let(:vulnerabilities) { [build(:vulnerability, package: "left-pad")] }
    let(:dependencies) { [dependency("left-pad[weird]", nil)] }

    it "does not strip bracket suffixes" do
      expect(filtered_vulnerabilities).to be_empty
    end
  end

  context "with no parsed version" do
    let(:dependencies) { [dependency("rack", nil)] }

    it "keeps matching advisories as a safety fallback" do
      expect(filtered_vulnerabilities).to contain_exactly(rack_vulnerability)
    end
  end

  context "with an unparseable advisory range" do
    let(:vulnerabilities) { [rack_vulnerability] }
    let(:dependencies) { [dependency("rack", "1.0.0")] }

    before do
      allow(rack_vulnerability).to receive(:advisory).and_raise(ArgumentError, "bad range")
    end

    it "keeps matching advisories as a safety fallback" do
      expect(filtered_vulnerabilities).to contain_exactly(rack_vulnerability)
    end
  end

  context "with explicitly requested dependency names" do
    let(:dependencies) { [] }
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

    it "cleans repo contents after failed parsing" do
      filtered_vulnerabilities

      expect_cleanup
    end
  end

  context "with nuget" do
    let(:package_ecosystem) { "nuget" }
    let(:package_manager) { "nuget" }

    it "returns unfiltered advisories", :aggregate_failures do
      expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability, rack_vulnerability)
      expect(Dependabot::Files::Fetcher).not_to have_received(:call)
      expect(Dependabot::Files::Parser).not_to have_received(:call)
      expect_no_cleanup
    end
  end

  context "with no repo contents path" do
    let(:repo_contents_path) { nil }

    it "returns unfiltered advisories", :aggregate_failures do
      expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability, rack_vulnerability)
      expect(Dependabot::Files::Fetcher).not_to have_received(:call)
      expect(Dependabot::Files::Parser).not_to have_received(:call)
      expect_no_cleanup
    end
  end

  context "with no vulnerabilities" do
    let(:vulnerabilities) { [] }

    it "does not fetch dependencies", :aggregate_failures do
      expect(filtered_vulnerabilities).to be_empty
      expect(Dependabot::Files::Fetcher).not_to have_received(:call)
      expect(Dependabot::Files::Parser).not_to have_received(:call)
      expect_no_cleanup
    end
  end

  context "with standalone mode", :standalone do
    let(:security_updates_only) { true }

    it "returns advisories applicable to parsed dependencies" do
      expect(filtered_vulnerabilities).to contain_exactly(rails_vulnerability)
    end

    context "without an applicable advisory" do
      let(:dependencies) { [] }

      it "raises the skip-job exception for a security-only run" do
        expect { filtered_vulnerabilities }
          .to raise_error(Dependabot::Job::NoApplicableVulnerabilitiesError, /No applicable vulnerabilities/)
      end

      context "with a version update run" do
        let(:security_updates_only) { false }

        it "returns an empty result" do
          expect(filtered_vulnerabilities).to be_empty
        end
      end
    end
  end

  def dependency(name, version)
    Dependabot::Dependency.new(
      name: name,
      package_manager: "bundler",
      version: version,
      requirements: []
    )
  end

  def expect_cleanup
    expect(Open3).to have_received(:popen3).with(*cleanup_command("reset", "--hard"))
    expect(Open3).to have_received(:popen3).with(*cleanup_command("clean", "-fdx"))
  end

  def cleanup_command(*args)
    ["git", "-C", repo_contents_path, *args]
  end

  def expect_no_cleanup
    expect(Open3).not_to have_received(:popen3)
  end
end
