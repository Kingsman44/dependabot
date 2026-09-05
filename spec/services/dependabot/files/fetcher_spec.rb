# frozen_string_literal: true

require "tmpdir"

RSpec.describe Dependabot::Files::Fetcher do
  subject(:file_fetcher) do
    described_class.call(
      project_name: project_name,
      config_entry: config_entry,
      credentials: credentials,
      repo_contents_path: repo_contents_path,
      directories: directories
    )
  end

  let(:project_name) { "namespace/project" }
  let(:package_manager) { "bundler" }
  let(:commit) { "commit" }
  let(:repo_contents_path) { "path" }
  let(:directories) { ["/"] }
  let(:config_entry) { { package_manager: package_manager, branch: nil, exclude_paths: [] } }
  let(:credentials) { [Dependabot::Credential.new(git_source)] }
  let(:git_source) do
    {
      "type" => "git_source",
      "host" => URI(AppConfig.gitlab_url).authority,
      "username" => "x-access-token",
      "password" => "token"
    }
  end

  let(:default_fetcher) do
    instance_double(Dependabot::Bundler::FileFetcher, source: default_source, commit: commit, clone_repo_contents: nil)
  end
  let(:aggregate_fetcher) do
    instance_double(Dependabot::Bundler::FileFetcher, source: aggregate_source, commit: commit,
                                                      clone_repo_contents: nil)
  end

  def source(directory: nil, directories: nil)
    Dependabot::Source.new(
      provider: "gitlab",
      hostname: URI(AppConfig.gitlab_url).authority,
      api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
      repo: project_name,
      branch: nil,
      directory: directory,
      directories: directories
    )
  end

  before do
    allow(Dependabot::FileFetchers).to receive(:for_package_manager)
      .with(package_manager)
      .and_return(Dependabot::Bundler::FileFetcher)
    allow(Dependabot::Bundler::FileFetcher).to receive(:new) do |args|
      fetcher_for(args.fetch(:source))
    end
  end

  context "with configured directories" do
    let(:files) { [Dependabot::DependencyFile.new(name: "Gemfile", directory: "/", content: "")] }
    let(:default_source) { source }
    let(:aggregate_source) { source(directories: directories) }
    let(:directory_fetcher) { instance_double(Dependabot::Bundler::FileFetcher, files: files) }

    def fetcher_for(source)
      return aggregate_fetcher if source.directories == directories
      return directory_fetcher if source.directory == "/"

      default_fetcher
    end

    it "returns files from configured directories", :aggregate_failures do
      expect(file_fetcher.files).to eq([files])
      expect(file_fetcher.source).to eq(aggregate_source)
      expect(file_fetcher.commit).to eq(commit)
      expect(aggregate_fetcher).to have_received(:clone_repo_contents)
    end
  end

  context "with glob directories" do
    let(:repo_contents_path) { Dir.mktmpdir }
    let(:directories) { ["/ruby-*"] }
    let(:matched_directories) { ["/ruby-1", "/ruby-2"] }
    let(:files) do
      matched_directories.map do |directory|
        Dependabot::DependencyFile.new(name: "Gemfile", directory: directory, content: "")
      end
    end
    let(:default_source) { source }
    let(:aggregate_source) { source(directories: matched_directories) }

    def fetcher_for(source)
      return default_fetcher if source.directory.nil? && source.directories.nil?
      return aggregate_fetcher if source.directories == matched_directories

      index = matched_directories.index(source.directory)
      instance_double(Dependabot::Bundler::FileFetcher, files: [files.fetch(index)]) if index
    end

    before do
      matched_directories.each do |directory|
        FileUtils.mkdir_p(File.join(repo_contents_path, directory.delete_prefix("/")))
      end
    end

    it "expands glob directories", :aggregate_failures do
      expect(file_fetcher.files).to eq(files.zip)
      expect(file_fetcher.source).to eq(aggregate_source)
      expect(file_fetcher.commit).to eq(commit)
      expect(default_fetcher).to have_received(:clone_repo_contents)
    end
  end
end
