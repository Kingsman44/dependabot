# frozen_string_literal: true

module RegistryAuth
  class Resolver < ApplicationService
    PROFILE_KEYS = %w[
      provider token_file service_account_token_file allowed_projects
      allowed_registry_urls allowed_registry_types username max_token_lifetime_seconds safety_margin_seconds
    ].freeze

    class Resolution
      attr_reader :credentials, :deadline_monotonic

      def initialize(credentials, deadline_monotonic)
        @credentials = credentials
        @deadline_monotonic = deadline_monotonic
      end

      def inspect
        "#<#{self.class.name} credentials=[REDACTED]>"
      end
    end

    def initialize(project_name:, registries:)
      @project_name = project_name
      @registries = registries
      @leases = {}
    end

    def call
      authorized_registries = registries.map do |name, registry|
        profile_name = registry.fetch("oidc-provider")
        profile = profile_for(profile_name)
        authorize!(profile_name, profile, registry)
        [name, profile_name, profile, registry]
      end

      credentials = resolve_credentials(authorized_registries)
      Resolution.new(credentials, leases.values.map(&:deadline_monotonic).min)
    end

    private

    attr_reader :project_name, :registries, :leases

    def profile_for(name)
      profile = UpdaterConfig.registry_auth_profiles[name]
      raise ConfigurationError, "is not configured" unless profile.is_a?(Hash)

      validate_profile!(profile)
      profile
    rescue ConfigurationError => e
      raise ConfigurationError, "Registry auth profile '#{name}' #{e.message}"
    end

    def validate_profile!(profile)
      provider = TokenExchange.provider_for(profile)
      unexpected = profile.keys - PROFILE_KEYS - provider::PROFILE_KEYS
      raise ConfigurationError, "has unknown settings" if unexpected.any?

      required = %w[allowed_projects allowed_registry_urls max_token_lifetime_seconds safety_margin_seconds] +
                 provider::REQUIRED_PROFILE_KEYS
      missing = required.reject { |key| profile[key].present? }
      raise ConfigurationError, "is missing required settings" if missing.any?

      validate_profile_values!(profile)
    end

    def validate_profile_values!(profile)
      raise ConfigurationError, "has invalid project or registry allowlists" unless
        string_list?(profile["allowed_projects"]) && string_list?(profile["allowed_registry_urls"])
      raise ConfigurationError, "has invalid token lifetime settings" unless
        positive_integer?(profile["max_token_lifetime_seconds"]) && positive_integer?(profile["safety_margin_seconds"])

      FileTokenSource.path_for(profile)
      TokenExchange.provider_for(profile).validate_profile!(profile)
      validate_registry_allowlists!(profile)
      raise ConfigurationError, "has an invalid username" unless
        profile["username"].nil? || nonempty_string?(profile["username"])
    end

    def validate_registry_allowlists!(profile)
      types = profile.fetch("allowed_registry_types", ["maven-repository"])
      raise ConfigurationError, "has invalid allowed registry types" unless
        string_list?(types) && (types - RegistryAdapter::TYPES.values).empty?

      profile["allowed_registry_urls"].each do |url|
        raise ConfigurationError, "contains an invalid registry URL" unless
          UrlScope.new(url).valid?
      end
    end

    def authorize!(profile_name, profile, registry)
      allowed_types = profile.fetch("allowed_registry_types", ["maven-repository"])
      registry_url = RegistryAdapter.new(registry).url
      return if profile["allowed_projects"].include?(project_name) &&
                allowed_types.include?(RegistryAdapter::TYPES[registry["type"]]) &&
                profile["allowed_registry_urls"].any? { |url| UrlScope.new(url).allows?(registry_url) }

      raise AuthorizationError, "Registry auth profile '#{profile_name}' is not authorized for this project or registry"
    end

    def resolve_credentials(authorized_registries)
      authorized_registries.to_h do |name, profile_name, profile, registry|
        lease = leases[profile_name] ||= acquire_lease(profile)
        [name, RegistryAdapter.new(registry).credentials(lease)]
      end
    end

    def acquire_lease(profile)
      requested_at = monotonic_time
      subject_token = FileTokenSource.call(path: FileTokenSource.path_for(profile))
      response = TokenExchange.call(profile: profile, subject_token: subject_token)
      build_lease(profile, response, requested_at)
    end

    def build_lease(profile, response, requested_at)
      required = UpdaterConfig.updater_container_run_timeout + UpdaterConfig.updater_container_startup_timeout +
                 profile.fetch("safety_margin_seconds")
      elapsed = monotonic_time - requested_at
      CredentialLease.new(
        response: response,
        configured_username: profile["username"],
        requested_at: requested_at,
        elapsed: elapsed,
        maximum_lifetime: profile.fetch("max_token_lifetime_seconds"),
        required_lifetime: required,
        safety_margin: profile.fetch("safety_margin_seconds")
      )
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def string_list?(value)
      value.is_a?(Array) && value.any? && value.all? { |item| nonempty_string?(item) }
    end

    def nonempty_string?(value)
      value.is_a?(String) && value.present?
    end

    def positive_integer?(value)
      value.is_a?(Integer) && value.positive?
    end
  end
end
