# frozen_string_literal: true

module Dependabot
  class DependencySnapshot
    # @param entries [Array<Hash>]
    def initialize(entries:)
      @entries = entries
    end

    attr_reader :entries

    # @return [Array<String>]
    def dependency_names
      entries.flat_map { |entry| entry.fetch(:dependencies).map(&:name) }.uniq
    end
  end
end
