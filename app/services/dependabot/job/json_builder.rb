# frozen_string_literal: true

module Dependabot
  module Job
    class JsonBuilder < ApplicationService
      def initialize(context:)
        @context = context
      end

      def call
        { "credentials" => job_credentials, "job" => job }.tap { |payload| validate!(payload) }
      end

      private

      attr_reader :context

      delegate :project,
               :update_job,
               :config_entry,
               :credentials,
               :dependency_names,
               :dependency_group_to_refresh,
               :ignore_rules?,
               :security_updates_only?,
               to: :context

      def validate!(payload)
        log(:info, "Validating generated job JSON against schema")
        schemer = JSONSchemer.schema(Schemas.updater_job_schema)
        result = Schemas::ValidationResult.new(schemer.validate(payload))
        return if result.success?

        raise Schemas::ValidationError, "Invalid updater job JSON:\n#{result.error_message}"
      end

      def job
        config_fields.merge(dependency_fields).tap do |payload|
          payload["dependencies"] = dependency_names.presence
        end
      end

      def config_fields
        {
          "allowed-updates" => Array(config_entry[:allow]).map { |entry| kebab_hash(entry) },
          "commit-message-options" => commit_message_options,
          "cooldown" => kebab_hash(config_entry[:cooldown]),
          "dependency-groups" => dependency_groups || [],
          "experiments" => ::Experiments::FEATURES,
          "ignore-conditions" => ignore_conditions,
          "max-updater-run-time" => 2700,
          "package-manager" => config_entry.fetch(:package_manager),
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
          "updating-a-pull-request" => dependency_names.present? || dependency_group_to_refresh.present?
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

      def ignore_conditions
        return [] if ignore_rules?

        expanded_ignore_conditions
      end

      def expanded_ignore_conditions
        Array(config_entry[:ignore]).flat_map do |rule|
          versions = Array(fetch_value(rule, :versions, "versions")).presence || [nil]
          versions.map do |version|
            kebab_hash(rule.except(:versions, "versions").merge(version_requirement: version)).compact
          end
        end
      end

      def dependency_groups
        config_entry[:groups]&.map do |name, rules|
          rule_hash = kebab_hash(rules).except("applies-to")
          applies_to = fetch_value(rules, :applies_to, :"applies-to", "applies-to") || "version-updates"
          { "name" => name.to_s, "rules" => rule_hash, "applies-to" => applies_to }
        end
      end

      def job_credentials
        registry_credentials = project.configuration.allowed_registries(config_entry[:registries], with_secrets: true)

        [*credentials, *registry_credentials].map(&:to_h)
      end

      def existing_pull_requests
        context.existing_pull_requests.map { |merge_request| pull_request_dependencies(merge_request) }
      end

      def existing_group_pull_requests
        context.existing_group_pull_requests.map do |merge_request|
          {
            "dependency-group-name" => merge_request.dependency_group_name,
            "dependencies" => pull_request_dependencies(merge_request)
          }
        end
      end

      def security_advisories
        log(:info, "Filtering relevant security advisories based on dependency files")
        advisories = SecurityAdvisoryFilter.call(
          context: context,
          vulnerabilities: context.security_vulnerabilities.to_a
        ).map do |vulnerability|
          {
            "dependency-name" => vulnerability.package.downcase,
            "affected-versions" => vulnerability.vulnerable_version_range,
            "patched-versions" => Array(vulnerability.first_patched_version).compact,
            "unaffected-versions" => []
          }
        end
        log(:info, "Found #{advisories.size} relevant security advisories")

        advisories
      end

      def pull_request_dependencies(merge_request)
        merge_request.dependency_changes.map do |dependency|
          dependency_hash(dependency, merge_request)
        end
      end

      def dependency_hash(dependency, merge_request)
        {
          "dependency-name" => fetch_value(dependency, "dependency-name", "name"),
          "dependency-version" => fetch_value(dependency, "dependency-version", "version"),
          "dependency-removed" => fetch_value(dependency, "dependency-removed", "removed"),
          "directory" => fetch_value(dependency, "directory") || merge_request.directory
        }.compact
      end

      def fetch_value(hash, *keys)
        keys.each { |key| return hash[key] if hash.key?(key) }
        nil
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
