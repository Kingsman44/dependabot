# frozen_string_literal: true

describe Dependabot::DependencyVersionIndex do
  subject(:outcomes) { index.outcomes_for(change) }

  let(:index) { described_class.new(dependencies: dependencies, package_manager: "bundler") }
  let(:dependencies) { [dependency(version: current_version)] }
  let(:change) { dependency(version: target_version) }
  let(:current_version) { "7.1.0" }
  let(:target_version) { "7.1.0" }

  it "marks an equal version as current" do
    expect(outcomes).to eq([:current])
  end

  context "when the current version is greater" do
    let(:current_version) { "7.2.0" }

    it "marks the dependency as current" do
      expect(outcomes).to eq([:current])
    end
  end

  context "when the current version is lower" do
    let(:current_version) { "7.0.0" }

    it "marks the dependency as outdated" do
      expect(outcomes).to eq([:outdated])
    end
  end

  context "with duplicate current dependencies in one scope" do
    let(:dependencies) do
      [dependency(version: "7.0.0"), dependency(version: "7.2.0")]
    end

    it "compares the highest current version" do
      expect(outcomes).to eq([:current])
    end
  end

  context "with package name casing differences" do
    let(:dependencies) { [dependency(name: "Rails", version: current_version)] }

    it "normalizes package names" do
      expect(outcomes).to eq([:current])
    end
  end

  context "with the same package in multiple directories" do
    let(:dependencies) do
      [
        dependency(version: "7.2.0", directory: "/api"),
        dependency(version: "7.0.0", directory: "/web")
      ]
    end
    let(:change) { dependency(version: "7.1.0", directory: "/web") }

    it "uses only the matching directory version" do
      expect(outcomes).to eq([:outdated])
    end
  end

  context "with the same package in another explicit file" do
    let(:dependencies) { [dependency(version: current_version, files: ["Gemfile"])] }
    let(:change) { dependency(version: target_version, files: ["gems.rb"]) }

    it "marks the target file scope as removed" do
      expect(outcomes).to eq([:removed])
    end
  end

  context "with multiple requirement files" do
    let(:dependencies) { [dependency(version: current_version, files: ["Gemfile", "gems.rb"])] }
    let(:change) { dependency(version: target_version, files: ["Gemfile", "gems.rb"]) }

    it "returns one outcome per file" do
      expect(outcomes).to eq(%i[current current])
    end
  end

  context "when the declaration moved files" do
    let(:dependencies) { [dependency(version: current_version, files: ["gems.rb"])] }
    let(:change) do
      dependency(version: target_version, files: ["gems.rb"], previous_files: ["Gemfile"])
    end

    it "evaluates current and previous source files" do
      expect(outcomes).to eq(%i[current removed])
    end
  end

  context "when both dependencies lack file metadata" do
    let(:dependencies) { [dependency(version: current_version, files: [])] }
    let(:change) { dependency(version: target_version, files: []) }

    it "matches the no-file scopes by directory" do
      expect(outcomes).to eq([:current])
    end
  end

  context "when only the target has file metadata" do
    let(:dependencies) { [dependency(version: current_version, files: [])] }

    it "marks the comparison as inconclusive" do
      expect(outcomes).to eq([:inconclusive])
    end
  end

  context "when the dependency is absent from a non-empty snapshot" do
    let(:dependencies) { [dependency(name: "rack", version: "3.0.0")] }

    it "marks the dependency as removed" do
      expect(outcomes).to eq([:removed])
    end
  end

  context "with an empty dependency snapshot" do
    let(:dependencies) { [] }

    it "marks the comparison as inconclusive" do
      expect(outcomes).to eq([:inconclusive])
    end
  end

  context "with a blank target version" do
    let(:target_version) { nil }

    it "raises a comparison error" do
      expect { outcomes }.to raise_error(described_class::ComparisonError, /invalid version nil/)
    end
  end

  context "with an unparsable current version" do
    let(:current_version) { "not a version!" }

    it "raises a comparison error" do
      expect { outcomes }.to raise_error(described_class::ComparisonError, /not a version!/)
    end
  end

  def dependency(version:, name: "rails", directory: "/", files: ["Gemfile"], previous_files: [])
    {
      "name" => name,
      "version" => version,
      "directory" => directory,
      "requirements" => requirements(files),
      "previous_requirements" => requirements(previous_files)
    }
  end

  def requirements(files)
    files.map { |file| { "file" => file, "requirement" => ">= 0" } }
  end
end
