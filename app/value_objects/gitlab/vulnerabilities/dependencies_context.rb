# frozen_string_literal: true

module Gitlab
  module Vulnerabilities
    class DependenciesContext
      def initialize(config_entry:, dependencies:)
        @config_entry = config_entry
        @dependencies = dependencies
      end

      def vulnerable?
        vulnerabilities.any?
      end

      def vulnerabilities
        @vulnerabilities ||= candidate_vulnerabilities.select do |vulnerability|
          dependencies.any? { |dependency| affects_previous_version?(vulnerability, dependency) }
        end
      end

      def fixed_vulnerabilities
        fixed_vulnerabilities_by_package.transform_values { |entries| entries.map { |entry| entry.except("package") } }
      end

      private

      attr_reader :config_entry, :dependencies

      def fixed_vulnerabilities_by_package
        records_fixed_by_update.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |vulnerability, hash|
          entry = vulnerability_hash(vulnerability)
          hash[entry.fetch("package")] << entry
        end
      end

      def records_fixed_by_update
        vulnerabilities.select do |vulnerability|
          dependencies.any? { |dependency| vulnerability.advisory(package_manager).fixed_by?(dependency) }
        end
      end

      def vulnerability_hash(vulnerability)
        vulnerability.to_hash.merge("package_ecosystem" => config_entry[:package_ecosystem])
      end

      def candidate_vulnerabilities
        return [] unless advisory_ecosystem

        dependency_names.flat_map do |dependency_name|
          Vulnerability.active_vulnerability(advisory_ecosystem: advisory_ecosystem, package: dependency_name)
        end
      end

      def affects_previous_version?(vulnerability, dependency)
        previous_version = dependency.previous_version
        previous_version && vulnerability.advisory(package_manager).affects_version?(previous_version)
      end

      def dependency_names
        dependencies.map(&:name).uniq
      end

      def advisory_ecosystem
        Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[config_entry[:package_ecosystem]]
      end

      def package_manager
        config_entry.fetch(:package_manager)
      end
    end
  end
end
