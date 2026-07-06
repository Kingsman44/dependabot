# frozen_string_literal: true

module Update
  module Schedulers
    # Enqueue a security-only run for vulnerable dependencies skipped by normal allow rules.
    class SecurityUpdateScheduler < ApplicationService
      include DependencyNameNormalizer

      # @param [Update::Job] update_job
      def initialize(update_job:)
        @update_job = update_job
      end

      # @return [void]
      def call
        return log(:warn, "Skipping security update run because dependency snapshot is empty") if dependencies.empty?
        return log(:info, "Ecosystem does not support security updates, skipping!") if advisory_ecosystem.blank?
        return log(:info, "No vulnerable dependencies found, skipping!") if target_dependency_names.empty?

        enqueue_backfill
        log(:info, "Enqueued security update run for #{target_dependency_names.count} vulnerable dependencies")
      end

      private

      attr_reader :update_job

      delegate :project, to: :update_job

      # @return [Array<String>]
      def target_dependency_names
        @target_dependency_names ||= vulnerable_dependencies
                                     .reject { |dependency| covered_by_version_update?(dependency) }
                                     .map { |dependency| dependency.fetch("name") }
                                     .uniq
      end

      # @return [Array<Hash>]
      def vulnerable_dependencies
        return [] if config_entry[:security_updates] == false

        dependencies.select { |dependency| vulnerable_dependency?(dependency) }
      end

      # @return [Array<Hash>]
      def dependencies
        @dependencies ||= Array(update_job.dependencies).select { |dependency| dependency["name"].present? }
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

        dependency_type_matches?(rule[:dependency_type],
                                 dependency) && dependency_name_matches?(rule[:dependency_name], dependency)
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

      # @return [Array<Hash>]
      def allow_rules
        @allow_rules ||= Array(config_entry[:allow])
      end

      # @return [Hash]
      def config_entry
        @config_entry ||= project.configuration.entry(
          name: update_job.name,
          package_ecosystem: update_job.package_ecosystem,
          directory: update_job.directory
        )
      end

      # @return [Hash<String, Array<Vulnerability>>]
      def vulnerabilities_by_name
        @vulnerabilities_by_name ||= if advisory_ecosystem.blank?
                                       {}
                                     else
                                       Vulnerability.where(advisory_ecosystem: advisory_ecosystem, withdrawn_at: nil)
                                                    .to_a
                                                    .group_by { |vulnerability| normalized(vulnerability.package) }
                                     end
      end

      # @return [String, nil]
      def advisory_ecosystem
        @advisory_ecosystem ||= Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[update_job.package_ecosystem]
      end

      # @return [void]
      def enqueue_backfill
        Dependencies::UpdateRunnerJob.perform_later(
          update_job.id,
          name: Update::Run::SECURITY_UPDATE,
          dependency_names: target_dependency_names,
          security_updates_only: true
        )
      end

      # @param name [String]
      # @return [String]
      def normalized(name)
        normalize(name, update_job.package_ecosystem)
      end
    end
  end
end
