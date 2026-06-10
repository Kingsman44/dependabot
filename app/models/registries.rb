# frozen_string_literal: true

class Registries
  # Fields that must use environment variable references
  AUTH_FIELDS = %w[token key password auth_key public_key_fingerprint].freeze
  METADATA_EXCLUDED_FIELDS = [*AUTH_FIELDS, "username"].freeze
  # The registry field can be plain text (it's a URL)
  REGISTRY_FIELD = "registry"
  SECRET_PATTERN = /\${{([^{}]+)}}/

  class InvalidSecretError < StandardError; end

  def initialize(registries)
    @registries = registries
    validate_secrets!
  end

  # @return [Hash]
  attr_reader :registries

  delegate :empty?, to: :registries

  # :reek:NestedIterators

  # Collect all environment variable names referenced in ${{VAR}} patterns across all registries
  #
  # @return [Set<String>]
  def secret_env_var_names
    @secret_env_var_names ||= registries.each_value.with_object(Set.new) do |registry, names|
      registry.each_value do |value|
        next unless value.is_a?(String)

        value.scan(SECRET_PATTERN) { |match| names.add(match[0]) }
      end
    end
  end

  # :reek:ControlParameter

  # Return registries matching filter
  #
  # @param [String] filter
  # @param [Boolean] metadata strip secret fields and usernames from returned credentials
  # @return [Array<Dependabot::Credential>]
  def select(filter, metadata: true)
    registries
      .select { |name, _registry| name.match?(filter) }
      .map do |name, registry|
        cred = registry
               .reject { |key, _| metadata && METADATA_EXCLUDED_FIELDS.include?(key) }
               .to_h { |key, value| [key, env_value(name, key, value)] }

        Dependabot::Credential.new(cred)
      end
  end

  # Object comparator
  # @param [Config] other
  # @return [Boolean]
  def ==(other)
    self.class == other.class && registries == other.registries
  end

  private

  # Validate that all auth fields use environment variable references
  #
  # @raise [InvalidSecretError] if any auth field contains plain text secret
  # @return [void]
  def validate_secrets!
    registries.each do |name, registry|
      AUTH_FIELDS.each do |field|
        next unless registry.key?(field)

        value = registry[field]
        next if value.nil? || value.match?(SECRET_PATTERN)

        raise InvalidSecretError,
              "Registry '#{name}' field '#{field}' must use environment variable syntax ${{VAR_NAME}}, " \
              "plain text secrets are not allowed"
      end
    end
  end

  # Fetch value from environment for auth field
  #
  # @param [String] registry_name
  # @param [String] key
  # @param [Object] value
  # @return [Object]
  def env_value(registry_name, key, value)
    return value unless METADATA_EXCLUDED_FIELDS.include?(key) && value.match?(SECRET_PATTERN)

    env_val = value.scan(SECRET_PATTERN).flatten.reduce(value) do |val, env_key|
      val.gsub("${{#{env_key}}}", ENV[env_key] || "")
    end

    if env_val.blank?
      ApplicationHelper.log(:warn, "Detected empty value for '#{key}' in configuration of '#{registry_name}' registry")
    end

    env_val
  end
end
