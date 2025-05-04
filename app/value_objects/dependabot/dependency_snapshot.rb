# frozen_string_literal: true

module Dependabot
  class DependencySnapshot
    # @param [Dependabot::MultiDirFileFetcher] multi_dir_file_fetcher
    # @param [String] repo_contents_path
    # @param [Hash] config_entry
    # @param [Array<Hash>] credentials
    def initialize(multi_dir_file_fetcher:, repo_contents_path:, config_entry:, credentials:)
      @multi_dir_file_fetcher = multi_dir_file_fetcher
      @repo_contents_path = repo_contents_path
      @config_entry = config_entry
      @credentials = credentials
      @dependency_name = dependency_name
    end
  end
end
