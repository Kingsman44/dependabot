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

        vulnerabilities.select { |vulnerability| dependency_names.include?(normalized(vulnerability.package)) }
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

      # @return [Set<String>]
      def dependency_names
        @dependency_names ||= Set.new(snapshot.dependency_names.map { |name| normalized(name) }).tap do |names|
          names.merge(Array(context.dependency_names).map { |name| normalized(name) })
        end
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
        name.to_s.downcase
      end
    end
  end
end
