# frozen_string_literal: true

describe Update::TargetDependencies, :integration do
  subject(:target_names) { described_class.call(update_job) }

  let(:project) { create(:project) }
  let(:update_job) { project.update_jobs.first }
  let(:dependencies) do
    [
      dependency("rails", requirements: [{ "file" => "Gemfile", "requirement" => ">= 0" }]),
      dependency("rack", requirements: []),
      dependency("sidekiq", requirements: [])
    ]
  end
  let(:rails_vulnerability) { create_vulnerability("rails") }

  before do
    update_job.update!(dependencies: dependencies)
    rails_vulnerability
    create_vulnerability("rack")
  end

  it "returns vulnerable direct and indirect dependencies" do
    update_config(allow: [])

    expect(target_names).to contain_exactly("rails", "rack")
  end

  it "excludes dependencies covered by type allow rules" do
    update_config(allow: [{ dependency_type: "direct" }])

    expect(target_names).to contain_exactly("rack")
  end

  it "returns no targets when an all-dependency rule covers them" do
    update_config(allow: [{ dependency_type: "all" }])

    expect(target_names).to be_empty
  end

  it "keeps dependencies when allow rules restrict update types" do
    update_config(allow: [{ dependency_type: "direct", update_types: ["version-update:semver-patch"] }])

    expect(target_names).to contain_exactly("rails", "rack")
  end

  it "matches named allow rules case-insensitively with wildcards" do
    update_config(allow: [{ dependency_type: "all", dependency_name: "RAI*" }])

    expect(target_names).to contain_exactly("rack")
  end

  context "with blank dependency fields" do
    let(:dependencies) do
      [
        dependency("rails", version: nil, requirements: []),
        dependency("", requirements: []),
        dependency("rack", requirements: [])
      ]
    end

    it "ignores dependencies without a name or version" do
      expect(target_names).to contain_exactly("rack")
    end
  end

  context "with an unsupported advisory ecosystem" do
    before do
      update_job.update!(package_ecosystem: "docker")
    end

    it "returns no targets" do
      expect(target_names).to be_empty
    end
  end

  context "when an advisory version range cannot be parsed" do
    let(:dependencies) { [dependency("rails", requirements: [])] }

    before do
      allow(Vulnerability).to receive(:where).and_return([rails_vulnerability])
      allow(rails_vulnerability).to receive(:advisory).and_raise(ArgumentError, "bad range")
    end

    it "keeps the dependency as a safe fallback" do
      expect(target_names).to contain_exactly("rails")
    end
  end

  def update_config(attrs)
    entry = project.configuration.updates.first.merge(attrs)
    project.configuration.update!(updates: [entry])
  end

  def create_vulnerability(package)
    create(:vulnerability, package: package, vulnerable_version_range: ["< 2.0.0"])
  end

  def dependency(name, requirements:, version: "1.0.0")
    { "name" => name, "version" => version, "requirements" => requirements }
  end
end
