# frozen_string_literal: true

module Dependabot
  module Job
    class SecurityAdvisoryFilter < ApplicationService
      include StandaloneModeConcern
      include ShellCommand
      include DependencyNameNormalizer

      SKIPPED_ECOSYSTEMS = %w[nuget].freeze

      # @param context [Dependabot::Job::Context]
      # @param vulnerabilities [Array<Vulnerability>]
      # @param repo_contents_path [String, nil]
      def initialize(context:, vulnerabilities:, repo_contents_path:)
        @context = context
        @vulnerabilities = vulnerabilities
        @repo_contents_path = repo_contents_path
      end

      # @return [Array<Vulnerability>]
      def call
        return vulnerabilities if vulnerabilities.empty?
        return vulnerabilities if skip_dependency_parse?

        log(:info, "Performing vulnerable dependency lookup")
        fetch_dependencies!
        filtered_vulnerabilities
      rescue Dependabot::Job::NoApplicableVulnerabilitiesError => e
        raise e
      rescue StandardError => e
        log_error(e, message_prefix: "Failed to perform vulnerable dependency lookup, returning all advisories")
        vulnerabilities
      end

      private

      attr_reader :context, :vulnerabilities, :repo_contents_path, :dependencies_by_name

      delegate :project, :config_entry, :credentials, :directories, to: :context

      # @return [Array<Vulnerability>] filtered vulnerabilities
      def filtered_vulnerabilities
        vulnerabilities
          .select { |vulnerability| relevant_vulnerability?(vulnerability) }
          .tap { |filtered| log(:info, "Found #{filtered.size} relevant security advisories") }
      end

      # @return [Boolean]
      def skip_dependency_parse?
        repo_contents_path.blank? || skipped_ecosystem?(config_entry[:package_ecosystem])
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

      # Fetch dependencies and ensure no residual changes remain after parsing dependency files
      #
      # @return [Hash<String, Array<Dependabot::Dependency>>]
      def fetch_dependencies!
        @dependencies_by_name = snapshot.dependencies.group_by { |dependency| normalized(dependency.name) }
      ensure
        log(:debug, "Resetting repository contents after dependency parse")
        out = run_shell_cmd(["git", "-C", repo_contents_path, "reset", "--hard"], stream_output: false)
        out += run_shell_cmd(["git", "-C", repo_contents_path, "clean", "-fdx"], stream_output: false)
        log(:debug, out.join.strip) if out.any?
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
        log(:debug, "Fetching dependency list")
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
        normalize(name, config_entry[:package_ecosystem])
      end
    end
  end
end
