# frozen_string_literal: true

module Dependabot
  module Files
    class Parser < ApplicationService
      # @param multi_dir_file_fetcher [Dependabot::MultiDirFileFetcher]
      # @param repo_contents_path [String, nil]
      # @param config_entry [Hash]
      # @param credentials [Array<Dependabot::Credential>]
      def initialize(multi_dir_file_fetcher:, repo_contents_path:, config_entry:, credentials:)
        @multi_dir_file_fetcher = multi_dir_file_fetcher
        @repo_contents_path = repo_contents_path
        @config_entry = config_entry
        @credentials = credentials
      end

      # @return [Dependabot::DependencySnapshot]
      def call
        DependencySnapshot.new(entries: entries)
      end

      private

      attr_reader :multi_dir_file_fetcher, :repo_contents_path, :config_entry, :credentials

      # @return [Array<Hash>]
      def entries
        multi_dir_file_fetcher.files.map { |files| entry_for(files) }
      end

      # @param files [Array<Dependabot::DependencyFile>]
      # @return [Hash]
      def entry_for(files)
        log(:debug, "Fetching dependency information from files: [#{files.map(&:name).join(', ')}]")
        { name: files.first.directory, files: files, dependencies: parse(files) }
      end

      # @param files [Array<Dependabot::DependencyFile>]
      # @return [Array<Dependabot::Dependency>]
      def parse(files)
        parser_for(files).parse
      end

      # @param files [Array<Dependabot::DependencyFile>]
      # @return [Dependabot::FileParsers::Base]
      def parser_for(files)
        Dependabot::FileParsers.for_package_manager(config_entry.fetch(:package_manager)).new(
          dependency_files: files,
          source: source_for(files),
          credentials: credentials,
          repo_contents_path: repo_contents_path,
          reject_external_code: config_entry[:reject_external_code],
          options: config_entry[:updater_options]
        )
      end

      # @param files [Array<Dependabot::DependencyFile>]
      # @return [Dependabot::Source]
      def source_for(files)
        multi_dir_file_fetcher.source.clone.tap do |source|
          source.directory = files.first.directory
          source.directories = nil
        end
      end
    end
  end
end
