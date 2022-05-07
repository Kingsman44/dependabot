# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    # Vulnerability alert issue template
    #
    class IssueTemplate < ApplicationService
      # Issue template
      #
      # @param [Hash] vulnerability
      def initialize(vulnerability:, manifest_file:)
        @description = vulnerability["description"]
        @package = vulnerability["package"]
        @source_url = vulnerability["source_url"]
        @patched_versions = vulnerability["patched_versions"]
        @affected_versions = vulnerability["affected_versions"]
        @severity = vulnerability["severity"]
        @package_ecosystem = vulnerability["package_ecosystem"]
        @identifiers = vulnerability["identifiers"]
        @references = vulnerability["references"]
        @manifest_file = manifest_file
      end

      attr_reader :description,
                  :package,
                  :source_url,
                  :patched_versions,
                  :affected_versions,
                  :severity,
                  :package_ecosystem,
                  :identifiers,
                  :references,
                  :manifest_file

      def call
        heading_table = Terminal::Table.new(style: { border: :markdown }) do |table|
          table.headings = ["Package", "Severity", "Affected versions", "Patched versions", "IDs"]
          table << [
            "#{package} (#{Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[package_ecosystem]})",
            severity,
            affected_versions.join(","),
            patched_versions.join(","),
            identifiers.map { |it| "`#{it}`" }.join(",")
          ]
        end

        <<~MARKDOWN
          ⚠️ `dependabot-gitlab` has detected security vulnerability in `#{manifest_file}` for `#{package}` but was unable to update it! ⚠️

          * #{source_url}

          #{heading_table}

          # Description

          #{description}

          # References

          * #{references.join("\n* ")}
        MARKDOWN
      end
    end
  end
end
