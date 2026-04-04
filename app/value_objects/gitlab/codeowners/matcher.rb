# frozen_string_literal: true

module Gitlab
  module Codeowners
    class Matcher
      FNMATCH_FLAGS = File::FNM_PATHNAME | File::FNM_DOTMATCH

      # @param rules [Array<Gitlab::Codeowners::Parser::Rule>]
      # @param file_paths [Array<String>]
      def initialize(rules, file_paths)
        @rules = rules
        @file_paths = file_paths
      end

      # Resolve unique owners for all matched files
      #
      # @return [Array<String>] unique owner identifiers
      def resolve
        file_paths.flat_map { |file_path| owners_for(file_path) }.uniq
      end

      private

      attr_reader :rules, :file_paths

      # @param file_path [String]
      # @return [Array<String>]
      def owners_for(file_path)
        rules_by_section.flat_map { |_section, section_rules| section_owners(section_rules, file_path) }.uniq
      end

      def rules_by_section
        @rules_by_section ||= rules.group_by(&:section)
      end

      # @param section_rules [Array<Gitlab::Codeowners::Parser::Rule>]
      # @param file_path [String]
      # @return [Array<String>]
      def section_owners(section_rules, file_path)
        matching = matching_rules(section_rules, file_path)
        return [] if matching.any?(&:exclusion?)

        rule = matching.reject(&:exclusion?).last
        resolve_owners(rule)
      end

      # @param rule [Gitlab::Codeowners::Parser::Rule, nil]
      # @return [Array<String>]
      def resolve_owners(rule)
        return [] unless rule

        rule.owners.empty? ? rule.section&.default_owners || [] : rule.owners
      end

      # @param section_rules [Array<Gitlab::Codeowners::Parser::Rule>]
      # @param file_path [String]
      # @return [Array<Gitlab::Codeowners::Parser::Rule>]
      def matching_rules(section_rules, file_path)
        section_rules.select { |rule| match_pattern?(rule.pattern, file_path) }
      end

      # @param pattern [String]
      # @param file_path [String]
      # @return [Boolean]
      def match_pattern?(pattern, file_path)
        if pattern.end_with?("/")
          match_directory_pattern?(pattern, file_path)
        elsif pattern.start_with?("/")
          File.fnmatch(pattern.delete_prefix("/"), file_path, FNMATCH_FLAGS)
        elsif pattern.include?("/") || pattern.include?("**")
          File.fnmatch(pattern, file_path, FNMATCH_FLAGS)
        else
          File.fnmatch(pattern, File.basename(file_path), FNMATCH_FLAGS) ||
            File.fnmatch(pattern, file_path, FNMATCH_FLAGS)
        end
      end

      # @param pattern [String]
      # @param file_path [String]
      # @return [Boolean]
      def match_directory_pattern?(pattern, file_path)
        dir = pattern.delete_prefix("/").delete_suffix("/")
        file_path.start_with?("#{dir}/")
      end
    end
  end
end
