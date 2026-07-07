# frozen_string_literal: true

RSpec.describe Gitlab::Vulnerabilities::DependenciesContext do
  subject(:context) { described_class.new(config_entry: config_entry, dependencies: dependencies) }

  let(:config_entry) do
    {
      package_ecosystem: "bundler",
      package_manager: "bundler"
    }
  end
  let!(:vulnerability) do
    create(
      :vulnerability,
      package: "actionpack",
      advisory_ecosystem: "RUBYGEMS",
      vulnerable_version_range: [">= 7.0.0, < 7.1.0"],
      first_patched_version: [">= 7.1.0"]
    )
  end
  let(:dependencies) do
    [
      Dependabot::Dependency.new(
        name: "actionpack",
        package_manager: "bundler",
        version: "7.1.0",
        previous_version: "7.0.0",
        requirements: [],
        previous_requirements: []
      )
    ]
  end

  it "detects vulnerabilities fixed by updated dependencies", :aggregate_failures do
    expect(context).to be_vulnerable
    expect(context.vulnerabilities).to include(vulnerability)
    expect(context.fixed_vulnerabilities.fetch("actionpack")).to include(
      hash_including("severity" => vulnerability.severity, "package_ecosystem" => "bundler")
    )
  end
end
