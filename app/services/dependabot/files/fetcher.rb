# frozen_string_literal: true

module Dependabot
  module Files
    class Fetcher < ApplicationService
      include ConfigHelper

      # @param project_name [String]
      # @param config_entry [Hash]
      # @param credentials [Array<Dependabot::Credential>]
      # @param repo_contents_path [String]
      # @param directories [Array<String>]
      def initialize(project_name:, config_entry:, credentials:, repo_contents_path:, directories:)
        @project_name = project_name
        @config_entry = config_entry
        @credentials = credentials
        @repo_contents_path = repo_contents_path
        @directories = directories
      end

      # @return [Dependabot::MultiDirFileFetcher]
      def call
        return multi_file_fetcher if directories.any? { |directory| glob?(directory) }

        file_fetcher
      end

      private

      attr_reader :project_name, :config_entry, :credentials, :repo_contents_path, :directories

      # @return [Dependabot::MultiDirFileFetcher]
      def file_fetcher
        fetcher = create_file_fetcher(directories: directories)
        fetcher.clone_repo_contents
        Dependabot::MultiDirFileFetcher.new(source: fetcher.source, commit: fetcher.commit, files: dependency_files)
      end

      # @return [Dependabot::MultiDirFileFetcher]
      def multi_file_fetcher
        log(:info, "Glob pattern detected, fetching files for all matching directories")
        create_file_fetcher.clone_repo_contents
        matched_directories = expanded_directories
        fetcher = create_file_fetcher(directories: matched_directories)

        Dependabot::MultiDirFileFetcher.new(
          source: fetcher.source,
          commit: fetcher.commit,
          files: dependency_files_for(matched_directories)
        )
      end

      # @return [Array<Array<Dependabot::DependencyFile>>]
      def dependency_files
        dependency_files_for(directories)
      end

      # @param target_directories [Array<String>]
      # @return [Array<Array<Dependabot::DependencyFile>>]
      def dependency_files_for(target_directories)
        files = target_directories.filter_map { |directory| files_in_directory(directory) }
        raise Dependabot::DependencyFileNotFound, target_directories.join(", ") if files.flatten.empty?

        files
      end

      # @param directory [String]
      # @return [Array<Dependabot::DependencyFile>, nil]
      def files_in_directory(directory)
        create_file_fetcher(directory: directory).files
      rescue Dependabot::DependencyFileNotFound
        log(:debug, "  no files found in #{directory}, skipping")
        nil
      end

      # @return [Array<String>]
      def expanded_directories
        Dir.chdir(repo_contents_path) do
          directories.flat_map { |directory| expand_directory(directory) }.uniq
        end
      end

      # @param directory [String]
      # @return [Array<String>]
      def expand_directory(directory)
        return [directory] unless glob?(directory)

        Dir.glob(directory.delete_prefix("/"), File::FNM_DOTMATCH)
           .select { |file| File.directory?(file) }
           .map { |dir| "/#{dir}" }
      end

      # @param directory [String, nil]
      # @param directories [Array<String>, nil]
      # @return [Dependabot::FileFetchers::Base]
      def create_file_fetcher(directory: nil, directories: nil)
        Dependabot::FileFetchers.for_package_manager(config_entry.fetch(:package_manager)).new(
          credentials: credentials,
          repo_contents_path: repo_contents_path,
          source: source(directory: directory, directories: directories),
          update_config: update_config
        )
      end

      # @param directory [String, nil]
      # @param directories [Array<String>, nil]
      # @return [Dependabot::Source]
      def source(directory: nil, directories: nil)
        Dependabot::SourceWrapper.call(
          repo: project_name,
          branch: config_entry[:branch],
          directory: directory,
          directories: directories
        )
      end

      # @return [Dependabot::Config::UpdateConfig]
      def update_config
        Dependabot::Config::UpdateConfig.new(exclude_paths: config_entry[:exclude_paths])
      end
    end
  end
end
