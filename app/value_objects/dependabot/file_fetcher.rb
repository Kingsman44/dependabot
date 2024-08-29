# frozen_string_literal: true

module Dependabot
  # File fetcher wrapper with support for files from multiple directories
  #
  class FileFetcher
    def initialize(source:, files:, commit:)
      @source = source
      @files = files
      @commit = commit
    end

    attr_reader :source, :files, :commit
  end
end
