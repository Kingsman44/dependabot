# frozen_string_literal: true

describe Gitlab::Codeowners::Resolver do
  subject(:result) { described_class.call(updated_files: updated_files) }

  let(:tmpdir) { Dir.mktmpdir }

  after do
    RequestStore.clear!
    FileUtils.remove_entry(tmpdir)
  end

  def write_codeowners(relative_path, content)
    full_path = File.join(tmpdir, relative_path)
    FileUtils.mkdir_p(File.dirname(full_path))
    File.write(full_path, content)
  end

  def dependency_file(name:, directory: "/")
    instance_double(Dependabot::DependencyFile, name: name, directory: directory)
  end

  context "when CODEOWNERS is in the root" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @ruby-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team]).and_return([42])
    end

    it "returns matched owners as resolved user IDs" do
      expect(result.users).to eq([42])
    end
  end

  context "when CODEOWNERS is in docs/" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("docs/CODEOWNERS", "Gemfile @docs-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[docs-owner]).and_return([10])
    end

    it "finds it and returns resolved user IDs" do
      expect(result.users).to eq([10])
    end
  end

  context "when CODEOWNERS is in .gitlab/" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners(".gitlab/CODEOWNERS", "Gemfile @gitlab-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[gitlab-owner]).and_return([11])
    end

    it "finds it and returns resolved user IDs" do
      expect(result.users).to eq([11])
    end
  end

  context "when CODEOWNERS exists in multiple locations" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @root-owner\n")
      write_codeowners(".gitlab/CODEOWNERS", "Gemfile @gitlab-owner\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[root-owner]).and_return([1])
    end

    it "uses the first found (root takes priority)" do
      expect(result.users).to eq([1])
    end
  end

  context "when no CODEOWNERS file exists" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before { RequestStore[:repo_contents_path] = tmpdir }

    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end

  context "when repo_contents_path is not available" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before { RequestStore[:repo_contents_path] = nil }

    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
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
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "frontend/ @frontend-team\n")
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
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @ruby-team\nGemfile.lock @ruby-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team]).and_return([42])
    end

    it "strips leading slash and resolves correctly" do
      expect(result.users).to eq([42])
    end
  end

  context "when no rules match the updated files" do
    let(:updated_files) { [dependency_file(name: "README.md")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "*.rb @ruby-team\n")
    end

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
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @ruby-team\npackage.json @js-team\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[ruby-team js-team]).and_return([42, 43])
    end

    it "resolves unique owners from all matched files" do
      expect(result.users).to eq([42, 43])
    end
  end

  context "with group owners" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @org/backend-team\n")
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/backend-team]).and_return([100])
    end

    it "resolves groups via GroupFinder", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to eq([100])
    end
  end

  context "with role owners" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @@maintainer\n")
    end

    it "ignores roles and returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end

  context "with mixed owner types" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @alice @org/frontend-team @@maintainer @bob\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[alice bob]).and_return([42, 43])
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/frontend-team]).and_return([100])
    end

    it "categorizes and resolves each type correctly", :aggregate_failures do
      expect(result.users).to eq([42, 43])
      expect(result.groups).to eq([100])
    end
  end

  context "when finders return nil" do
    let(:updated_files) { [dependency_file(name: "Gemfile")] }

    before do
      RequestStore[:repo_contents_path] = tmpdir
      write_codeowners("CODEOWNERS", "Gemfile @unknown @org/nonexistent\n")
      allow(Gitlab::UserFinder).to receive(:find).with(%w[unknown]).and_return(nil)
      allow(Gitlab::GroupFinder).to receive(:find).with(%w[org/nonexistent]).and_return(nil)
    end

    it "returns nil for both", :aggregate_failures do
      expect(result.users).to be_nil
      expect(result.groups).to be_nil
    end
  end
end
