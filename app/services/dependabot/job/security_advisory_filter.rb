# frozen_string_literal: true

module Dependabot
  module Job
    class SecurityAdvisoryFilter < ApplicationService
      SKIPPED_ECOSYSTEMS = %w[nuget].freeze

      # @param context [Dependabot::Job::Context::Service, Dependabot::Job::Context::Standalone]
      # @param vulnerabilities [Array<Vulnerability>]
      # @param repo_contents_path [String, nil]
      def initialize(context:, vulnerabilities:, repo_contents_path: ENV["DEPENDABOT_REPO_CONTENTS_PATH"])
        @context = context
        @vulnerabilities = vulnerabilities
        @repo_contents_path = repo_contents_path
      end

      # @return [Array<Vulnerability>]
      def call
        return vulnerabilities if vulnerabilities.empty?
        return vulnerabilities if skip_dependency_parse?

        vulnerabilities.select { |vulnerability| relevant_vulnerability?(vulnerability) }
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to filter security advisories by dependency files, using all advisories")
        vulnerabilities
      end

      private

      attr_reader :context, :vulnerabilities, :repo_contents_path

      delegate :project, :config_entry, :credentials, :directories, to: :context

      # @return [Boolean]
      def skip_dependency_parse?
        repo_contents_path.blank? || skipped_ecosystem?(config_entry[:package_ecosystem]) ||
          skipped_ecosystem?(config_entry[:package_manager])
      end

      # @param ecosystem [String, nil]
      # @return [Boolean]
      def skipped_ecosystem?(ecosystem)
        SKIPPED_ECOSYSTEMS.include?(ecosystem.to_s)
      end

      # @param vulnerability [Vulnerability]
      # @return [Boolean]
      def relevant_vulnerability?(vulnerability)
        dependencies = matching_dependencies(vulnerability)
        return requested_dependency?(vulnerability) if dependencies.empty?

        dependencies.any? { |dependency| affected_dependency?(vulnerability, dependency) }
      end

      # @param vulnerability [Vulnerability]
      # @return [Array<Dependabot::Dependency>]
      def matching_dependencies(vulnerability)
        dependencies_by_name.fetch(normalized(vulnerability.package), [])
      end

      # @return [Hash<String, Array<Dependabot::Dependency>>]
      def dependencies_by_name
        @dependencies_by_name ||= snapshot.dependencies.group_by { |dependency| normalized(dependency.name) }
      end

      # @param vulnerability [Vulnerability]
      # @param dependency [Dependabot::Dependency]
      # @return [Boolean]
      def affected_dependency?(vulnerability, dependency)
        versions = dependency_versions(dependency)
        return true if versions.empty?

        advisory = vulnerability.advisory(config_entry.fetch(:package_manager))
        versions.any? { |version| advisory.affects_version?(version) }
      rescue StandardError
        true
      end

      # @param dependency [Dependabot::Dependency]
      # @return [Array<String>]
      def dependency_versions(dependency)
        Array(dependency.all_versions).compact
      end

      # @param vulnerability [Vulnerability]
      # @return [Boolean]
      def requested_dependency?(vulnerability)
        requested_dependency_names.include?(normalized(vulnerability.package))
      end

      # @return [Set<String>]
      def requested_dependency_names
        @requested_dependency_names ||= Set.new(Array(context.dependency_names).map { |name| normalized(name) })
      end

      # @return [Dependabot::DependencySnapshot]
      def snapshot
        Dependabot::Files::Parser.call(
          multi_dir_file_fetcher: file_fetcher,
          repo_contents_path: repo_contents_path,
          config_entry: config_entry,
          credentials: credentials
        )
      end

      # @return [Dependabot::MultiDirFileFetcher]
      def file_fetcher
        Dependabot::Files::Fetcher.call(
          project_name: project.name,
          config_entry: config_entry,
          credentials: credentials,
          repo_contents_path: repo_contents_path,
          directories: directories
        )
      end

      # @param name [String]
      # @return [String]
      def normalized(name)
        normalized_name = name.to_s.downcase
        return normalized_name unless pip_advisory_ecosystem?

        normalized_name.sub(/\[.*\]\z/, "")
      end

      # @return [Boolean]
      def pip_advisory_ecosystem?
        advisory_ecosystem == "PIP"
      end

      # @return [String, nil]
      def advisory_ecosystem
        @advisory_ecosystem ||= Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[package_ecosystem]
      end

      # @return [String, nil]
      def package_ecosystem
        package_manager = config_entry[:package_manager]
        DependabotEcosystem::PACKAGE_MANAGER_MAPPING.fetch(package_manager,
                                                           config_entry[:package_ecosystem] || package_manager)
      end
    end
  end
end
