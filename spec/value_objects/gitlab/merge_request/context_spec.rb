# frozen_string_literal: true

describe Gitlab::MergeRequest::Context do
  subject(:context) { described_class.new(project: project, config_entry: config_entry, change: change) }

  let(:project) { build(:project, name: "group/project") }
  let(:config_entry) do
    { package_ecosystem: "bundler", package_manager: "bundler", directory: "/", branch: "main" }
  end
  let(:change) do
    instance_double(
      Gitlab::MergeRequest::Change,
      dependencies: dependencies,
      updated_dependency_files: [],
      changed_directories: ["/api", "/web"]
    )
  end
  let(:dependencies) do
    [
      dependency("rails", "/api"),
      dependency("rails", "/web"),
      dependency("rack", "/api")
    ]
  end

  it "sets dependency directory metadata" do
    rails = context.dependencies.first
    rack = context.dependencies.last

    expect(rails.metadata[:directory]).to eq("/api")
    expect(rails.metadata[:updated_directories]).to contain_exactly("/api", "/web")
    expect(rack.metadata[:directory]).to eq("/api")
    expect(rack.metadata[:updated_directories]).to be_nil
  end

  it "builds the source from changed directories" do
    expect(context.source).to have_attributes(directory: nil, directories: ["/api", "/web"])
  end

  context "with vulnerabilities fixed by the update" do
    let!(:vulnerability) do
      create(
        :vulnerability,
        package: "rails",
        advisory_ecosystem: "RUBYGEMS",
        vulnerable_version_range: [">= 1.0.0, < 2.0.0"],
        first_patched_version: [">= 2.0.0"]
      )
    end

    it "detects vulnerabilities fixed by updated dependencies", :aggregate_failures do
      expect(context).to be_vulnerable
      expect(context.vulnerabilities).to include(vulnerability)
      fixed_vulnerabilities = context.fixed_vulnerabilities.fetch("rails")

      expect(fixed_vulnerabilities).to include(hash_including("severity" => vulnerability.severity))
    end
  end

  def dependency(name, directory)
    {
      "name" => name,
      "previous_version" => "1.0.0",
      "version" => "2.0.0",
      "requirements" => [{ "file" => "Gemfile", "requirement" => "~> 2.0", "groups" => [], "source" => nil }],
      "previous_requirements" => [{ "file" => "Gemfile", "requirement" => "~> 1.0", "groups" => [], "source" => nil }],
      "directory" => directory
    }
  end
end
