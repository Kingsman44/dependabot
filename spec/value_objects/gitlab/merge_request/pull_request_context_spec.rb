# frozen_string_literal: true

describe Gitlab::MergeRequest::PullRequestContext do
  subject(:context) { described_class.new(project: project, config_entry: config_entry, change: change) }

  let(:project) { build(:project, name: "group/project") }
  let(:config_entry) { { package_manager: "bundler", directory: "/", branch: "main" } }
  let(:change) do
    instance_double(
      Gitlab::MergeRequest::Change,
      dependencies: dependencies,
      updated_dependency_files: []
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
