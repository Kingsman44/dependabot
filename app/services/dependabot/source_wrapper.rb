# frozen_string_literal: true

module Dependabot
  class SourceWrapper < ApplicationService
    # @param repo [String]
    # @param branch [String, nil]
    # @param directory [String, nil]
    # @param directories [Array<String>, nil]
    def initialize(repo:, branch:, directory: nil, directories: nil)
      @repo = repo
      @branch = branch
      @directory = directory
      @directories = directories
    end

    # @return [Dependabot::Source]
    def call
      Dependabot::Source.new(
        provider: "gitlab",
        hostname: gitlab_uri.authority,
        api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
        repo: repo,
        branch: branch,
        directory: directory,
        directories: directories
      )
    end

    private

    attr_reader :repo, :branch, :directory, :directories

    # @return [URI]
    def gitlab_uri
      @gitlab_uri ||= URI(AppConfig.gitlab_url)
    end
  end
end
