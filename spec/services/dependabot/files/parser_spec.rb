# frozen_string_literal: true

RSpec.describe Dependabot::Files::Parser do
  subject(:parsed_snapshot) do
    described_class.call(
      config_entry: config_entry,
      credentials: credentials,
      multi_dir_file_fetcher: fetcher,
      repo_contents_path: nil
    )
  end

  include_context "with dependabot helper"

  let(:parser) { instance_double(Dependabot::Bundler::FileParser, parse: [dependency]) }
  let(:config_entry) { updates_config.first }
  let(:credentials) { [*Credentials.call(nil, with_secrets: true), *registries.values] }

  before do
    allow(Dependabot::FileParsers).to receive(:for_package_manager)
      .with("bundler")
      .and_return(Dependabot::Bundler::FileParser)
    allow(Dependabot::Bundler::FileParser).to receive(:new).and_return(parser)
  end

  it "returns parsed dependency snapshot", :aggregate_failures do
    expect(parsed_snapshot).to be_a(Dependabot::DependencySnapshot)
    expect(parsed_snapshot.entries).to eq([{ name: "/", files: fetcher.files.flatten, dependencies: [dependency] }])
    expect(Dependabot::Bundler::FileParser).to have_received(:new).with(parser_args)
  end

  def parser_args
    hash_including(
      credentials: credentials,
      dependency_files: fetcher.files.first,
      source: have_attributes(directory: "/"),
      repo_contents_path: nil
    )
  end
end
