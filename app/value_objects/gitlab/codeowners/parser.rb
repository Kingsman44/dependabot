# frozen_string_literal: true

module Gitlab
  module Codeowners
    class Parser
      Rule = Data.define(:pattern, :owners, :section, :exclusion) do
        alias_method :exclusion?, :exclusion
      end

      Section = Data.define(:name, :optional, :approvals_required, :default_owners)

      # Matches section headers: ^[Name][N] @owner1 @owner2
      SECTION_RE = /\A(\^?)\[([^\]]+)\](?:\[(\d+)\])?\s*(.*)\z/

      # @param content [String] raw CODEOWNERS file content
      def initialize(content)
        @content = content
      end

      # Parse CODEOWNERS content into structured rules
      #
      # @return [Array<Rule>]
      def parse
        current_section = nil

        valid_content.filter_map do |line|
          if (section = parse_section(line))
            current_section = section
            nil
          else
            parse_rule(line, current_section)
          end
        end
      end

      private

      # Valid content without comments and empty lines
      #
      # @return [Array<String>]
      def valid_content
        @valid_content ||= @content.lines.filter_map do |line|
          line = line.strip
          next if line.empty? || line.start_with?("#")

          line
        end
      end

      # @param line [String]
      # @return [Section, nil]
      def parse_section(line)
        match = SECTION_RE.match(line)
        return unless match

        owners = extract_owners(match[4])

        Section.new(
          name: match[2],
          optional: match[1] == "^",
          approvals_required: match[3].to_i,
          default_owners: owners
        )
      end

      # @param line [String]
      # @param section [Section, nil]
      # @return [Rule]
      def parse_rule(line, section)
        exclusion = line.start_with?("!")
        line = line.delete_prefix("!") if exclusion
        parts = line.split
        pattern = parts.shift
        owners = parts.empty? ? section&.default_owners || [] : parts

        Rule.new(pattern: pattern, owners: owners, section: section, exclusion: exclusion)
      end

      # @param owner_string [String]
      # @return [Array<String>]
      def extract_owners(owner_string)
        owner_string.split
      end
    end
  end
end
