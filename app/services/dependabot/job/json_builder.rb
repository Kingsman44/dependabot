# frozen_string_literal: true

module Dependabot
  module Job
    # :reek:TooManyMethods
    class JsonBuilder < ApplicationService
      include VulnerabilityEcosystemConcern

      def initialize(context:, repo_contents_path:)
        @context = context
        @repo_contents_path = repo_contents_path
      end

      def call
        payload = if credential_proxy_enabled
                    { "job" => job }.deep_merge({ "job" => { "credentials-metadata" => job_credentials } })
                  else
                    { "job" => job, "credentials" => job_credentials }
                  end

        payload.tap { |json| validate!(json) }
      end

      private

      attr_reader :context, :repo_contents_path

      delegate :project,
               :update_job,
               :config_entry,
               :credentials,
               :dependency_names,
               :dependency_group_to_refresh,
               :ignore_rules?,
               :security_updates_only?,
               :updating_pull_request?,
               :package_ecosystem,
               to: :context

      delegate :credential_proxy_enabled, to: UpdaterConfig

      def dependency_groups
        @dependency_groups ||= config_entry[:groups]&.map { |group| kebab_hash(group) }
      end

      def validate!(payload)
        log(:info, "Validating generated job JSON against schema")
        schemer = JSONSchemer.schema(Schemas.updater_job_schema)
        result = Schemas::ValidationResult.new(schemer.validate(payload))
        return if result.success?

        raise Schemas::ValidationError, "Invalid updater job JSON:\n#{result.error_message}"
      end

      def job
        {
          **config_fields,
          **update_behavior_fields,
          **dependency_fields
        }
      end

      def config_fields
        {
          "allowed-updates" => allowed_updates,
          "commit-message-options" => commit_message_options,
          "cooldown" => kebab_hash(config_entry[:cooldown]),
          "credentials-metadata" => job_credentials,
          "dependency-groups" => dependency_groups || [],
          "experiments" => ::Experiments::FEATURES,
          "ignore-conditions" => ignore_conditions,
          "max-updater-run-time" => UpdaterConfig.updater_container_run_timeout,
          "package-manager" => config_entry.fetch(:package_manager)
        }
      end

      def update_behavior_fields
        {
          "reject-external-code" => config_entry[:reject_external_code],
          "requirements-update-strategy" => config_entry[:versioning_strategy],
          "update-subdependencies" => false,
          "vendor-dependencies" => config_entry[:vendor] || false,
          "lockfile-only" => config_entry[:versioning_strategy] == :lockfile_only
        }
      end

      def dependency_fields
        {
          "dependency-group-to-refresh" => dependency_group_to_refresh,
          "existing-pull-requests" => existing_pull_requests,
          "existing-group-pull-requests" => existing_group_pull_requests,
          "security-advisories" => security_advisories,
          "security-updates-only" => security_updates_only?,
          "source" => source,
          "updating-a-pull-request" => updating_pull_request?,
          "dependencies" => dependency_names.presence
        }
      end

      def source
        {
          "provider" => "gitlab",
          "repo" => project.name,
          "directories" => context.directories,
          "branch" => config_entry[:branch],
          "api-endpoint" => "#{AppConfig.gitlab_url}/api/v4",
          "hostname" => URI(AppConfig.gitlab_url).host
        }.compact
      end

      def commit_message_options
        options = config_entry[:commit_message_options] || {}

        {
          "prefix" => options[:prefix],
          "prefix-development" => options[:prefix_development],
          "include-scope" => options[:include_scope] == "scope"
        }.compact
      end

      def existing_group_pull_requests
        return [] unless updating_pull_request?

        context.existing_group_pull_requests.map do |merge_request|
          {
            "dependency-group-name" => merge_request.dependency_group_name,
            "dependencies" => pull_request_dependencies(merge_request)
          }
        end
      end

      def existing_pull_requests
        return [] unless updating_pull_request?

        context.existing_pull_requests.filter_map do |merge_request|
          dependencies = pull_request_dependencies(merge_request)
          next if dependencies.empty?

          {
            "pr-number" => merge_request.iid,
            "dependencies" => dependencies
          }
        end
      end

      def pull_request_dependencies(merge_request)
        merge_request.dependency_changes.map do |dependency|
          {
            "dependency-name" => dependency["name"],
            "dependency-version" => dependency["version"],
            "dependency-removed" => dependency["removed"],
            "directory" => dependency["directory"] || sole_changed_directory(merge_request)
          }.compact
        end
      end

      # @param [MergeRequest] merge_request
      # @return [String, nil]
      def sole_changed_directory(merge_request)
        merge_request.changed_directories.first if merge_request.changed_directories.one?
      end

      def security_advisories
        SecurityAdvisoryFilter.call(
          context: context,
          vulnerabilities: target_security_vulnerabilities,
          repo_contents_path: repo_contents_path
        ).map do |vulnerability|
          {
            "dependency-name" => vulnerability.package.downcase,
            "affected-versions" => vulnerability.vulnerable_version_range,
            "patched-versions" => Array(vulnerability.first_patched_version).compact,
            "unaffected-versions" => []
          }
        end
      end

      def target_security_vulnerabilities
        vulnerabilities = context.security_vulnerabilities
        return vulnerabilities unless security_updates_only? && dependency_names.present?

        requested_names = dependency_names.map { |name| normalize(name, package_ecosystem) }
        vulnerabilities.select do |vulnerability|
          requested_names.include?(normalize(vulnerability.package, package_ecosystem))
        end
      end

      def allowed_updates
        return [{ "dependency-type" => "all" }] if security_updates_only? && !updating_pull_request?

        Array(config_entry[:allow]).map { |entry| kebab_hash(entry) }
      end

      def ignore_conditions
        return [] if ignore_rules?

        Array(config_entry[:ignore]).flat_map do |rule|
          versions = Array(rule[:versions]).presence || [nil]
          versions.map do |version|
            kebab_hash(rule.except(:versions).merge(version_requirement: version)).compact
          end
        end
      end

      def job_credentials
        registry_credentials = project.configuration.allowed_registries(
          config_entry[:registries],
          metadata: credential_proxy_enabled
        )

        [*credentials, *registry_credentials].map(&:to_h)
      end

      def kebab_hash(hash)
        return if hash.nil?

        hash.to_h.transform_keys { |key| key.to_s.tr("_", "-") }.transform_values { |value| convert_value(value) }
      end

      def convert_value(value)
        return value.map { |item| item.is_a?(Hash) ? kebab_hash(item) : item } if value.is_a?(Array)
        return kebab_hash(value) if value.is_a?(Hash)

        value
      end
    end
  end
end
