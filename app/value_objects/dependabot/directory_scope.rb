# frozen_string_literal: true

module Dependabot
  class DirectoryScope
    attr_reader :directories

    def self.from_config(config_entry)
      new(config_entry[:directories] || config_entry[:directory])
    end

    def initialize(values)
      @directories = Array(values).compact_blank.uniq.freeze
    end

    def to_a
      directories.dup
    end

    def same?(values)
      other = self.class.new(values).directories
      directories.difference(other).empty? && other.difference(directories).empty?
    end

    def covers?(values)
      self.class.new(values).directories.all? { |directory| covered?(directory) }
    end

    def overlaps?(values)
      directories.intersect?(self.class.new(values).directories)
    end

    private

    def covered?(directory)
      directories.any? { |pattern| File.fnmatch?(pattern, directory, File::FNM_DOTMATCH) }
    end
  end
end
