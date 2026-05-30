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
      dependencies.map(&:name).uniq
    end

    # @return [Array<Dependabot::Dependency>]
    def dependencies
      entries.flat_map { |entry| entry.fetch(:dependencies) }
    end

    # @return [Hash<String, Array<Dependabot::Dependency>>]
    def dependencies_by_name
      @dependencies_by_name ||= dependencies.group_by { |dependency| normalized_name(dependency.name) }
    end

    private

    # @param name [String]
    # @return [String]
    def normalized_name(name)
      name.to_s.downcase
    end
  end
end
