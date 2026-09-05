# frozen_string_literal: true

module Gitlab
  module MergeRequest
    class Context
      def initialize(project:, config_entry:, change:)
        @project = project
        @config_entry = config_entry
        @change = change
      end

      attr_reader :project, :config_entry, :change

      def dependency_files
        @dependency_files ||= change.updated_dependency_files.map do |file|
          Dependabot::DependencyFile.new(
            name: file.fetch("name"),
            content: file["content"],
            directory: file.fetch("directory", "/"),
            type: file.fetch("type", "file"),
            support_file: file.fetch("support_file", false),
            content_encoding: file.fetch("content_encoding", "utf-8"),
            deleted: file.fetch("deleted", false),
            operation: file.fetch("operation", "update")
          )
        end
      end

      def dependencies
        @dependencies ||= change.dependencies.map do |dependency|
          Dependabot::Dependency.new(
            name: dependency.fetch("name"), package_manager: config_entry.fetch(:package_manager),
            version: dependency["version"], previous_version: dependency["previous_version"],
            requirements: requirements(dependency, "requirements"),
            previous_requirements: requirements(dependency, "previous_requirements"),
            metadata: dependency_metadata(dependency)
          )
        end
      end

      def dependency_names
        @dependency_names ||= dependencies.map(&:name).uniq
      end

      def vulnerabilities
        @vulnerabilities ||= candidate_vulnerabilities.select do |vulnerability|
          dependencies.any? { |dependency| affects_previous_version?(vulnerability, dependency) }
        end
      end

      def source
        @source ||= Dependabot::Source.new(
          provider: "gitlab",
          hostname: AppConfig.gitlab_url.authority,
          api_endpoint: "#{AppConfig.gitlab_url}/api/v4",
          repo: project.name,
          directories: change.changed_directories,
          branch: config_entry[:branch]
        )
      end

      def package_manager
        config_entry.fetch(:package_manager)
      end

      def production?
        dependencies.first&.production? || false
      end

      def vulnerable?
        vulnerabilities.any?
      end

      def fixed_vulnerabilities
        fixed_vulnerabilities_by_package.transform_values do |entries|
          entries.map { |entry| entry.except("package") }
        end
      end

      private

      def requirements(dependency, key)
        Array(dependency[key]).map(&:deep_symbolize_keys)
      end

      def dependency_metadata(dependency)
        {
          directory: dependency["directory"],
          updated_directories: updated_directories(dependency)
        }.compact
      end

      def updated_directories(dependency)
        directories = directories_by_dependency_name[dependency.fetch("name")]
        directories if directories.many?
      end

      def directories_by_dependency_name
        change.dependencies.each_with_object({}) do |dependency, collection|
          collection[dependency.fetch("name")] ||= []
          collection[dependency.fetch("name")] << dependency["directory"] if dependency["directory"]
        end.transform_values(&:uniq)
      end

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

      def advisory_ecosystem
        Github::Vulnerabilities::Fetcher::PACKAGE_ECOSYSTEMS[config_entry[:package_ecosystem]]
      end
    end
  end
end
