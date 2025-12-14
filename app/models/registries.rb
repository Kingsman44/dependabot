# frozen_string_literal: true

class Registries
  # Fields that must use environment variable references
  AUTH_FIELDS = %w[token key password auth_key public_key_fingerprint].freeze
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

  # Return registries matching filter
  #
  # @param [String] filter
  # @return [Array<Dependabot::Credential>]
  def select(filter)
    registries
      .select { |name, _registry| name.match?(filter) }
      .map do |name, registry|
        cred = registry.map { |key, value| [key, env_value(name, key, value)] }.to_h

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
    return value unless ["username", *AUTH_FIELDS].include?(key) && value.match?(SECRET_PATTERN)

    env_val = value.scan(SECRET_PATTERN).flatten.reduce(value) do |val, env_key|
      val.gsub("${{#{env_key}}}", ENV[env_key] || "")
    end

    if env_val.blank?
      ApplicationHelper.log(:warn, "Detected empty value for '#{key}' in configuration of '#{registry_name}' registry")
    end

    env_val
  end

  class Entity < Grape::Entity
    expose :registries, documentation: { type: "Hash" } do |entity, _options|
      entity.registries.deep_dup.transform_values { |registry| registry.except(*AUTH_FIELDS) }
    end

    # Example response used by Swagger
    #
    # @return [Hash]
    def self.example_response
      {
        :"docker-gitlab" => {
          type: "docker-registry",
          url: "registry.gitlab.com",
          username: "dependabot-bot",
          password: "${{DOCKER_PASSWORD}}"
        }
      }
    end
  end
end
