# frozen_string_literal: true

module Schemas
  HOURS_PATTERN = /^(0?\d|1\d|2[0-3])-(0?\d|1\d|2[0-3])$/
  TIME_PATTERN = /^(0?\d|1\d|2[0-3]):([0-5]\d)$/

  class ValidationError < StandardError; end

  class ValidationResult
    def initialize(result)
      @result = result
    end

    def success?
      errors.empty?
    end

    def failure?
      errors.any?
    end

    def error_message(separator = "\n")
      return "" if success?

      errors.join(separator)
    end

    private

    attr_reader :result

    def errors
      @errors ||= result.to_a
                        .filter_map { |error| error["error"]&.capitalize }
                        .sort
    end
  end

  class << self
    # Main configuration file schema
    #
    # @return [Hash]
    def configuration_schema
      @configuration_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/configuration.schema.json").to_s)
      )
    end

    # Schema to validate common base configuration file
    #
    # @return [Hash]
    def base_config_schema
      @base_config_schema ||= configuration_schema.deep_dup.tap do |schema|
        schema["required"] = ["version"]
        schema.deep_merge!({ "properties" => schema["properties"].except("updates") })
      end
    end

    # Schema to validate update-options part of configuration file
    #
    # @return [Hash]
    def update_options_schema
      @update_options_schema ||= configuration_schema.merge({ "required" => ["version"] })
    end

    # Schema for hex type
    #
    # @return [Hash]
    def registries_hex_schema
      @registries_hex_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/hex.schema.json").to_s)
      )
    end

    # Schema for configuration with key
    #
    # @return [Hash]
    def registries_key_schema
      @registries_key_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/key.schema.json").to_s)
      )
    end

    # Schema for configuration without auth
    #
    # @return [Hash]
    def registries_no_auth_schema
      @registries_no_auth_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/no-auth.schema.json").to_s)
      )
    end

    # Schema for configuration with password and username
    #
    # @return [Hash]
    def registries_password_schema
      @registries_password_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/password.schema.json").to_s)
      )
    end

    # Schema for a registry authenticated through an administrator-owned OIDC profile
    #
    # @return [Hash]
    def registries_oidc_schema
      @registries_oidc_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/oidc.schema.json").to_s)
      )
    end

    # Schema for configuration with token
    #
    # @return [Hash]
    def registries_token_schema
      @registries_token_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/registries/token.schema.json").to_s)
      )
    end

    # Schema for upstream updater job JSON
    #
    # @return [Hash]
    def updater_job_schema
      @updater_job_schema ||= JSON.parse(
        File.read(Rails.root.join("config/schemas/dependabot/updater/job.schema.json").to_s)
      )
    end

    # Schemas for upstream internal API callback payloads
    #
    # @return [Hash<String, Hash>]
    def internal_api_payload_schemas
      @internal_api_payload_schemas ||= Rails.root
                                             .glob("config/schemas/dependabot/updater/internal_api/*.schema.json")
                                             .to_h do |path|
                                               [path.basename(".schema.json").to_s, JSON.parse(path.read)]
                                             end
    end

    # Schema for one internal API callback endpoint
    #
    # @param endpoint [String, Symbol]
    # @return [Hash]
    def internal_api_payload_schema(endpoint)
      internal_api_payload_schemas.fetch(endpoint.to_s)
    end

    # Custom formats for JSONSchemer
    #
    # @return [Hash]
    def formats
      @formats ||= {
        "hours" => lambda do |instance, _format|
          HOURS_PATTERN.match?(instance)
        end,
        "schedule-time" => lambda do |instance, _format|
          TIME_PATTERN.match?(instance)
        end
      }
    end
  end
end
