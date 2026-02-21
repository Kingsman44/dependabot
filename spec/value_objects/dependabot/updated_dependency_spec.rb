# frozen_string_literal: true

describe Dependabot::UpdatedDependency do
  subject(:updated_dependency) do
    described_class.new(
      dependency: dependency,
      dependency_files: [instance_double(Dependabot::DependencyFile)],
      state: Dependabot::UpdatedDependency::HAS_UPDATES,
      updated_dependencies: updated_dependencies,
      updated_files: updated_files,
      vulnerable: false,
      auto_merge_rules: merge_rules
    )
  end

  include_context "with dependabot helper"

  let(:name) { "config" }
  let(:merge_rules) { nil }
  let(:vulnerability) { build(:vulnerability) }

  describe "auto-merge" do
    context "without auto-merge configured" do
      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with all dependencies ignored" do
      let(:merge_rules) do
        { ignore: [{ dependency_name: "*" }] }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with all dependencies allowed" do
      let(:merge_rules) do
        { allow: [{ dependency_name: "*" }] }
      end

      it { expect(updated_dependency).to be_auto_mergeable }
    end

    context "with explicit dependency name allowed" do
      let(:merge_rules) do
        { allow: [{ dependency_name: "config" }] }
      end

      it { expect(updated_dependency).to be_auto_mergeable }
    end

    context "with matching semver allowed" do
      let(:merge_rules) do
        {
          allow: [{
            dependency_name: "config",
            update_types: ["version-update:semver-minor"]
          }]
        }
      end

      it { expect(updated_dependency).to be_auto_mergeable }
    end

    context "with indirect dependency-type allowed" do
      let(:merge_rules) do
        {
          allow: [{
            dependency_name: "*",
            dependency_type: "indirect"
          }]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with security dependency-type allowed" do
      let(:merge_rules) do
        {
          allow: [
            {
              dependency_name: "*",
              dependency_type: "security"
            }
          ]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with non matching semver allowed" do
      let(:merge_rules) do
        {
          allow: [{
            dependency_name: "config",
            update_types: ["version-update:semver-major"]
          }]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with explicit dependency name ignored" do
      let(:merge_rules) do
        { ignore: [{ dependency_name: "config" }] }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with matching semver ignored" do
      let(:merge_rules) do
        {
          ignore: [{
            dependency_name: "config",
            update_types: ["version-update:semver-minor"]
          }]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with production dependency-type ignored" do
      let(:merge_rules) do
        {
          ignore: [
            {
              dependency_name: "*",
              dependency_type: "production"
            }
          ]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with ignore overriding allowed config" do
      let(:merge_rules) do
        {
          allow: [{
            dependency_name: "*"
          }],
          ignore: [{
            dependency_name: "config",
            update_types: ["version-update:semver-minor"]
          }]
        }
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end

    context "with one of the merge request dependencies ignored" do
      let(:merge_rules) do
        {
          ignore: [{
            dependency_name: "rspec",
            update_types: ["version-update:semver-minor"]
          }]
        }
      end
      let(:updated_dependencies) do
        [
          Dependabot::Dependency.new(
            name: dependency.name,
            package_manager: dependency.package_manager,
            previous_requirements: [dependency.requirements.first],
            previous_version: dependency.version,
            version: "2.2.1",
            requirements: [dependency.requirements.first.merge({ requirement: "~> 2.2.1" })]
          ),
          Dependabot::Dependency.new(
            name: "rspec",
            package_manager: dependency.package_manager,
            previous_requirements: [{ requirement: "~> 3.10.0", groups: [:default], source: nil, file: "Gemfile" }],
            previous_version: "3.10.0",
            version: "3.11.0",
            requirements: [{ requirement: "~> 3.11.0", groups: [:default], source: nil, file: "Gemfile" }]
          )
        ]
      end

      it { expect(updated_dependency).not_to be_auto_mergeable }
    end
  end

  describe "versions" do
    it "returns current versions for all updated dependencies" do
      expect(updated_dependency.current_versions).to eq("config-2.2.1")
    end

    it "returns previous versions for all updated dependencies" do
      expect(updated_dependency.previous_versions).to eq("config-2.1.0")
    end

    context "with multiple dependencies in unsorted order" do
      let(:updated_dependencies) do
        [
          Dependabot::Dependency.new(
            name: "zlib",
            package_manager: dependency.package_manager,
            previous_requirements: [],
            previous_version: "1.0.0",
            version: "2.0.0",
            requirements: []
          ),
          Dependabot::Dependency.new(
            name: "alib",
            package_manager: dependency.package_manager,
            previous_requirements: [],
            previous_version: "3.0.0",
            version: "4.0.0",
            requirements: []
          ),
          Dependabot::Dependency.new(
            name: "mlib",
            package_manager: dependency.package_manager,
            previous_requirements: [],
            previous_version: "5.0.0",
            version: "6.0.0",
            requirements: []
          )
        ]
      end

      it "returns current versions sorted by dependency name" do
        expect(updated_dependency.current_versions).to eq("alib-4.0.0/mlib-6.0.0/zlib-2.0.0")
      end

      it "returns previous versions sorted by dependency name" do
        expect(updated_dependency.previous_versions).to eq("alib-3.0.0/mlib-5.0.0/zlib-1.0.0")
      end
    end
  end
end
