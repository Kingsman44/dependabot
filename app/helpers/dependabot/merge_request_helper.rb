# frozen_string_literal: true

module Dependabot
  module MergeRequestHelper
    # Check if MR title matches a dependency name, handling grouped dependencies and directory suffixes
    #
    # @param [String] title
    # @param [String] dependency_name
    # @param [String] directory
    # @return [Boolean]
    def dependency_title_match?(title, dependency_name, directory)
      dep_pattern = "[Bb]ump #{Regexp.escape(dependency_name)}(?=[, ]|$)"
      return title.match?(/(#{dep_pattern}).*(in #{Regexp.escape(directory)})$/) if directory != "/"

      title.match?(/#{dep_pattern}/)
    end
  end
end
