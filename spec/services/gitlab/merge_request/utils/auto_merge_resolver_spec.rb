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
  let(:version) { "7.1.0" }
  let(:previous_version) { "7.0.0" }
  let(:dependencies) do
    [
      Dependabot::Dependency.new(
        name: "actionpack",
        package_manager: "bundler",
        version: version,
        previous_version: previous_version,
        requirements: [],
        previous_requirements: []
      )
    ]
  end

  it "evaluates auto-merge rules against changed dependencies" do
    expect(auto_mergeable).to be(true)
  end

  context "with update-type ignore rule" do
    let(:config_entry) do
      {
        package_manager: "bundler",
        auto_merge: {
          squash: false,
          ignore: [{ dependency_name: "*", update_types: ["version-update:semver-major"] }]
        }
      }
    end

    it "allows updates that do not match the ignored update type" do
      expect(auto_mergeable).to be(true)
    end

    context "when update type matches" do
      let(:version) { "8.0.0" }

      it "ignores the update" do
        expect(auto_mergeable).to be(false)
      end
    end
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
