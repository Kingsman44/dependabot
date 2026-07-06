# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    # Vulnerability alert issue template
    #
    class IssueTemplate < ApplicationService
      # Issue template
      #
      # @param [Vulnerability] vulnerability
      # @param [Gitlab::Vulnerabilities::DependencyContext] dependency_context
      def initialize(vulnerability, dependency_context)
        @description = vulnerability.description
        @package = vulnerability.package
        @permalink = vulnerability.permalink
        @patched_versions = vulnerability.first_patched_version
        @affected_versions = vulnerability.vulnerable_version_range
        @severity = vulnerability.severity
        @advisory_ecosystem = vulnerability.advisory_ecosystem
        @identifiers = vulnerability.identifiers
        @references = vulnerability.references
        @dependency_context = dependency_context
      end

      attr_reader :description,
                  :package,
                  :permalink,
                  :patched_versions,
                  :affected_versions,
                  :severity,
                  :advisory_ecosystem,
                  :identifiers,
                  :references,
                  :dependency_context

      delegate :directory, to: :dependency_context

      def call
        heading_table = Terminal::Table.new(style: { border: :markdown }) do |terminal_table|
          headings = ["Package", "Severity", "Affected versions", "Patched versions"]
          table = [
            "#{package} (#{advisory_ecosystem})",
            severity,
            affected_versions.join(","),
            patched_versions.join(",")
          ]

          if dependency_context.latest_resolvable_version
            headings.push("Latest esolvable version")
            table.push(dependency_context.latest_resolvable_version)
          end

          if dependency_context.explanation
            headings.push("Explanation")
            table.push(dependency_context.explanation)
          end

          terminal_table.headings = [*headings, "IDs"]
          terminal_table << [*table, identifiers.map { |identifier| "`#{identifier}`" }.join(",")]
        end

        <<~MARKDOWN
          ⚠️ `dependabot-gitlab` has detected security vulnerability for `#{package}` in #{location} but was unable to update it! ⚠️

          * #{permalink}

          #{heading_table}

          # Description

          #{description}

          # References

          * #{references.join("\n* ")}
        MARKDOWN
      end

      private

      def location
        @location ||= "path: `#{directory}`"
      end
    end
  end
end
