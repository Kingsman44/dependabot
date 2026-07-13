# frozen_string_literal: true

module Update
  class TargetDependencies < ApplicationService
    include VulnerabilityEcosystemConcern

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
        .select { |dependency| vulnerable_dependency?(dependency) }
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

    # @param name [String]
    # @return [String]
    def normalized(name)
      normalize(name, update_job.package_ecosystem)
    end
  end
end
