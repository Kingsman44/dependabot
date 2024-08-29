# frozen_string_literal: true

describe Dependabot::Files::Fetcher do
  subject(:file_fetcher) do
    described_class.call(
      project_name: project_name,
      config_entry: config_entry,
      credentials: credentials,
      repo_contents_path: "path"
    )
  end

  let(:commit) { "commit" }
  let(:repo_contents_path) { "path" }
  let(:project_name) { project.name }
  let(:package_ecosystem) { "bundler" }
  let(:config_entry) { project.configuration.entry(package_ecosystem: package_ecosystem) }

  let(:credentials) do
    [
      Dependabot::Credential.new({
        "type" => "git_source",
        "host" => URI(AppConfig.gitlab_url).host,
        "username" => "x-access-token",
        "password" => "token"
      })
    ]
  end

  let(:project) { build(:project) }

  context "without glob pattern" do
    let(:files) { ["file"] }
    let(:source) { Dependabot::SourceWrapper.call(repo: project.name, directory: "/", branch: nil) }

    let(:fetcher) do
      instance_double(
        Dependabot::Bundler::FileFetcher,
        files: files,
        source: source,
        commit: commit,
        clone_repo_contents: nil
      )
    end

    before do
      allow(Dependabot::SourceWrapper).to receive(:call)
        .with(repo: project.name, directory: "/", directories: nil, branch: nil)
        .and_return(source)
      allow(Dependabot::FileFetchers).to receive(:for_package_manager)
        .with(package_ecosystem)
        .and_return(Dependabot::Bundler::FileFetcher)
      allow(Dependabot::Bundler::FileFetcher).to receive(:new)
        .with(
          source: source,
          repo_contents_path: repo_contents_path,
          credentials: credentials
        )
        .and_return(fetcher)
    end

    it "returns file from single directory" do
      expect(file_fetcher.files).to eq(files)
      expect(file_fetcher.source).to eq(source)
      expect(file_fetcher.commit).to eq(commit)

      expect(fetcher).to have_received(:clone_repo_contents)
    end
  end
end
