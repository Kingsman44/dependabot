# frozen_string_literal: true

RSpec.describe Gitlab::MergeRequest::Utils::AutoMergeResolver do
  subject(:auto_mergeable) do
    described_class.call(config_entry: config_entry, dependencies: dependencies, vulnerable: vulnerable)
  end

  let(:vulnerable) { false }
  let(:config_entry) do
    {
      package_manager: "bundler",
      auto_merge: { squash: false, allow: [{ dependency_name: "actionpack" }] }
    }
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

  it "evaluates auto-merge rules against changed dependencies" do
    expect(auto_mergeable).to be(true)
  end

  context "with security dependency-type rule" do
    let(:config_entry) do
      {
        package_manager: "bundler",
        auto_merge: { squash: false, allow: [{ dependency_name: "actionpack", dependency_type: "security" }] }
      }
    end

    it "uses vulnerability status supplied by caller" do
      expect(auto_mergeable).to be(false)
      expect(described_class.call(config_entry: config_entry, dependencies: dependencies, vulnerable: true)).to be(true)
    end
  end
end
