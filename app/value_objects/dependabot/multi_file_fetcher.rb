# frozen_string_literal: true

module Dependabot
  # Wrapper around fetcher for multi directory support
  #
  class MultiFileFetcher
    def initialize(source:, files:, commit:)
      @source = source
      @files = files
      @commit = commit
    end

    attr_reader :source, :files, :commit
  end
end
