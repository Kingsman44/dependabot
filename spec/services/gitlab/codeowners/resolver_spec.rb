# frozen_string_literal: true

describe Gitlab::Codeowners::Resolver do
  subject(:result) { described_class.call(updated_files: updated_files, project: project, branch: branch) }

  let(:project_name) { "root/project" }
  let(:project) { build(:project, name: project_name) }
  let(:branch) { "main" }
  let(:updated_files) { [dependency_file(name: "Gemfile")] }
  let(:gitlab_project) { Gitlab::ObjectifiedHash.new(default_branch: "main") }
  let(:gitlab) { instance_double(Gitlab::Client, project: gitlab_project) }
  let(:not_found_response) do
    Gitlab::ObjectifiedHash.new(
      code: 404,
      parsed_response: "Not found",
      request: Gitlab::ObjectifiedHash.new(base_uri: "gitlab.com", path: "/file_contents")
    )
  end
  let(:not_found) { Gitlab::Error::NotFound.new(not_found_response) }

  before do
    allow(Gitlab::ClientWithRetry).to receive(:current).and_return(gitlab)
    allow(gitlab).to receive(:file_contents).and_raise(not_found)
  end

  def stub_codeowners(path, content)
    allow(gitlab).to receive(:file_contents).with(project_name, path, branch).and_return(content)
  end

  def dependency_file(name:, directory: "/")
    instance_double(Dependabot::DependencyFile, name: name, directory: directory)
  end

  context "when CODEOWNERS is in the root" do
    before do
      stub_codeowners("CODEOWNERS", "Gemfile @ruby-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team]).and_return([42])
    end

    it "returns matched owners as resolved user IDs" do
      expect(result.users).to eq([42])
    end
  end

  context "when CODEOWNERS is in docs/" do
    before do
      stub_codeowners("docs/CODEOWNERS", "Gemfile @docs-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[docs-owner]).and_return([10])
    end

    it "finds it and returns resolved user IDs" do
      expect(result.users).to eq([10])
    end
  end

  context "when CODEOWNERS is in .gitlab/" do
    before do
      stub_codeowners(".gitlab/CODEOWNERS", "Gemfile @gitlab-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[gitlab-owner]).and_return([11])
    end

    it "finds it and returns resolved user IDs" do
      expect(result.users).to eq([11])
    end
  end

  context "when CODEOWNERS exists in multiple locations" do
    before do
      stub_codeowners("CODEOWNERS", "Gemfile @root-owner\n")
      stub_codeowners(".gitlab/CODEOWNERS", "Gemfile @gitlab-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[root-owner]).and_return([1])
    end

    it "uses the first found root CODEOWNERS file" do
      expect(result.users).to eq([1])
    end
  end

  context "when no CODEOWNERS file exists" do
    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end

  context "with custom branch configuration" do
    let(:branch) { "release/1.0" }

    before do
      stub_codeowners("CODEOWNERS", "Gemfile @release-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[release-owner]).and_return([12])
    end

    it "fetches CODEOWNERS from the configured branch" do
      expect(result.users).to eq([12])
      expect(gitlab).to have_received(:file_contents).with(project_name, "CODEOWNERS", "release/1.0")
    end
  end

  context "without branch configuration" do
    subject(:result) { described_class.call(updated_files: updated_files, project: project) }

    before do
      stub_codeowners("CODEOWNERS", "Gemfile @default-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[default-owner]).and_return([13])
    end

    it "fetches CODEOWNERS from the project default branch" do
      expect(result.users).to eq([13])
      expect(gitlab).to have_received(:project).with(project_name)
    end
  end

  context "with files in a subdirectory" do
    let(:updated_files) do
      [
        dependency_file(name: "package.json", directory: "/frontend"),
        dependency_file(name: "yarn.lock", directory: "/frontend")
      ]
    end

    before do
      stub_codeowners("CODEOWNERS", "frontend/ @frontend-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[frontend-team]).and_return([20])
    end

    it "constructs correct paths and resolves owners" do
      expect(result.users).to eq([20])
    end
  end

  context "with files in root directory" do
    let(:updated_files) do
      [
        dependency_file(name: "Gemfile", directory: "/"),
        dependency_file(name: "Gemfile.lock", directory: "/")
      ]
    end

    before do
      stub_codeowners("CODEOWNERS", "Gemfile @ruby-team\nGemfile.lock @ruby-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team]).and_return([42])
    end

    it "strips leading slash and resolves correctly" do
      expect(result.users).to eq([42])
    end
  end

  context "when no rules match the updated files" do
    let(:updated_files) { [dependency_file(name: "README.md")] }

    before { stub_codeowners("CODEOWNERS", "*.rb @ruby-team\n") }

    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end

  context "with multiple files matching different owners" do
    let(:updated_files) do
      [
        dependency_file(name: "Gemfile"),
        dependency_file(name: "package.json")
      ]
    end

    before do
      stub_codeowners("CODEOWNERS", "Gemfile @ruby-team\npackage.json @js-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team js-team]).and_return([42, 43])
    end

    it "resolves unique owners from all matched files" do
      expect(result.users).to eq([42, 43])
    end
  end

  context "with group owners" do
    before do
      stub_codeowners("CODEOWNERS", "Gemfile @org/backend-team\n")
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/backend-team]).and_return([100])
    end

    it "resolves groups via GroupFinder", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to eq([100])
    end
  end

  context "with role owners" do
    before { stub_codeowners("CODEOWNERS", "Gemfile @@maintainer\n") }

    it "ignores roles and returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end

  context "with mixed owner types" do
    before do
      stub_codeowners("CODEOWNERS", "Gemfile @alice @org/frontend-team @@maintainer @bob\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[alice bob]).and_return([42, 43])
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/frontend-team]).and_return([100])
    end

    it "categorizes and resolves each type correctly", :aggregate_failures do
      expect(result.users).to eq([42, 43])
      expect(result.groups).to eq([100])
    end
  end

  context "when finders return nil" do
    before do
      stub_codeowners("CODEOWNERS", "Gemfile @unknown @org/nonexistent\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[unknown]).and_return(nil)
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/nonexistent]).and_return(nil)
    end

    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end
end
