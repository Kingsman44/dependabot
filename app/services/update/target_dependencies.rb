# frozen_string_literal: true

module Update
  class TargetDependencies < ApplicationService
    include DependencyNameNormalizer

    def initialize(update_job)
      @update_job = update_job
    end

    def call
      target_dependency_names
    end

    private

    attr_reader :update_job

    delegate :project, :package_ecosystem, :directory, :config_entry, to: :update_job

    # @return [Array<Hash>]
    def dependencies
      @dependencies ||= Array(update_job.dependencies).select { |dependency| dependency["name"].present? }
    end

    # @return [Array<Hash>]
    def allow_rules
      @allow_rules ||= Array(config_entry[:allow])
    end

    # @return [Hash<String, Array<Vulnerability>>]
    def vulnerabilities_by_name
      return @vulnerabilities_by_name if defined?(@vulnerabilities_by_name)

      ecosystem = advisory_ecosystem(package_ecosystem)
      return @vulnerabilities_by_name = {} if ecosystem.blank?

      @vulnerabilities_by_name = Vulnerability.where(advisory_ecosystem: ecosystem, withdrawn_at: nil)
                                              .to_a
                                              .group_by { |vulnerability| normalized(vulnerability.package) }
    end

    # @return [Array<String>]
    def target_dependency_names
      dependencies
        .select { |dependency| vulnerable_dependency?(dependency) && !covered_by_version_update?(dependency) }
        .map { |dependency| dependency.fetch("name") }
        .uniq
    end

    # @param dependency [Hash]
    # @return [Boolean]
    def vulnerable_dependency?(dependency)
      version = dependency["version"]
      return false if version.blank?

      vulnerabilities_by_name.fetch(normalized(dependency.fetch("name")), []).any? do |vulnerability|
        affects_version?(vulnerability, version)
      end
    end

    # @param vulnerability [Vulnerability]
    # @param version [String]
    # @return [Boolean]
    def affects_version?(vulnerability, version)
      vulnerability.advisory(config_entry.fetch(:package_manager)).affects_version?(version)
    rescue StandardError
      true
    end

    # @param dependency [Hash]
    # @return [Boolean]
    def covered_by_version_update?(dependency)
      allow_rules.any? { |rule| rule_covers_dependency?(rule, dependency) }
    end

    # @param rule [Hash]
    # @param dependency [Hash]
    # @return [Boolean]
    def rule_covers_dependency?(rule, dependency)
      return false if Array(rule[:update_types]).any?

      dependency_type_matches?(
        rule[:dependency_type],
        dependency
      ) && dependency_name_matches?(rule[:dependency_name], dependency)
    end

    # @param rule_type [String, nil]
    # @param dependency [Hash]
    # @return [Boolean]
    def dependency_type_matches?(rule_type, dependency)
      return true if rule_type.blank? || rule_type == "all"
      return true if rule_type == dependency_type(dependency)

      false
    end

    # @param rule_name [String, nil]
    # @param dependency [Hash]
    # @return [Boolean]
    def dependency_name_matches?(rule_name, dependency)
      return true if rule_name.blank?

      File.fnmatch?(rule_name.downcase, normalized(dependency.fetch("name")), File::FNM_EXTGLOB)
    end

    # @param dependency [Hash]
    # @return [String]
    def dependency_type(dependency)
      Array(dependency["requirements"]).any? ? "direct" : "indirect"
    end

    # @param name [String]
    # @return [String]
    def normalized(name)
      normalize(name, update_job.package_ecosystem)
    end
  end
end
