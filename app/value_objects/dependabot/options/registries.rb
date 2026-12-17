# frozen_string_literal: true

module Dependabot
  module Options
    # Dependabot configuration registries options
    #
    class Registries
      include ApplicationHelper

      # Registries options
      #
      # @param [Hash] registries
      def initialize(registries)
        @registries = registries
      end

      # Fetch configured registries
      #
      # @return [Hash]
      def transform
        return {} unless registries

        registries
          .stringify_keys
          .transform_values { |registry| transform_registry_values(registry) }
          .compact
      end

      private

      # @return [Hash]
      attr_reader :registries

      delegate :registries_token_schema,
               :registries_no_auth_schema,
               :registries_oidc_schema,
               :registries_hex_schema,
               :registries_key_schema,
               :registries_password_schema,
               to: Schemas

      # Update registry hash
      #
      # dependabot-core uses specific credentials hash depending on registry types with keys as strings
      # validate supported contracts and transform values to dependabot-core format unless all contracts fail
      #
      # @param [Hash] registry
      # @return [Hash]
      def transform_registry_values(registry)
        type = registry[:type]
        mapped_type = type_mapping[type]&.except(:schemas)
        return warn_unsupported_registry(type, registry) unless mapped_type

        result = config_validation_result(registry, type_mapping[type][:schemas])
        return warn_incorrect_registry(type, result.reverse.find(&:failure?), registry) unless result.any?(&:success?)

        transformers.fetch(type, transformers["default"]).call(registry, mapped_type).compact
      end

      # Log warning for partially configured credentials
      #
      # @param [String] type
      # @param [Schemas::ValidationResult] result
      # @param [Hash] registry
      # @return [nil]
      def warn_incorrect_registry(type, result, registry)
        message = "Detected schema errors for registry type '#{type}': [#{result.error_message('; ')}]"
        raise Schemas::ValidationError, message if oidc_registry?(registry)

        log(:error, message)
        nil
      end

      # Log warning for unsupported registry type
      #
      # @param [String] type
      # @param [Hash] registry
      # @return [nil]
      def warn_unsupported_registry(type, registry)
        message = "Registry type '#{type}' is not supported!"
        raise Schemas::ValidationError, message if oidc_registry?(registry)

        log(:error, message)
        nil
      end

      def oidc_registry?(registry)
        registry.key?(:"oidc-provider") || registry.key?("oidc-provider")
      end

      # Check if registry credentials block is valid
      #
      # @param [Hash] registry
      # @param [Array<Hash>] schemas
      # @return [Array<Schemas::ValidationResult>]
      def config_validation_result(registry, schemas)
        schemas.map { |schema| Schemas::ValidationResult.new(JSONSchemer.schema(schema).validate(registry)) }
      end

      # Strip protocol from registries of specific type
      #
      # Private npm and docker registries will not work if protocol is defined
      #
      # @param [String] type
      # @param [String] url
      # @return [String]
      def strip_protocol(type, url)
        return url unless %w[npm-registry docker-registry terraform-registry].include?(type)

        url.gsub(%r{https?://}, "")
      end

      # Host of a registry url
      #
      # The credential proxy only authenticates requests by matching the credential host.
      # Nuget feeds like GitLab group level package registries serve package downloads
      # from urls outside the feed service index, so the host has to be set for them.
      #
      # @param [String] url
      # @return [String, nil]
      def url_host(url)
        URI.parse(url.to_s).host
      rescue URI::InvalidURIError
        nil
      end

      # Type mapping from yml values in config file to supported schemas
      #
      # @return [Hash]
      def type_mapping
        @type_mapping ||= {
          "maven-repository" => {
            type: "maven_repository",
            url: "url",
            schemas: [registries_no_auth_schema, registries_password_schema, registries_oidc_schema]
          },
          "docker-registry" => {
            type: "docker_registry",
            url: "registry",
            schemas: [registries_no_auth_schema, registries_password_schema, registries_oidc_schema]
          },
          "npm-registry" => {
            type: "npm_registry",
            url: "registry",
            schemas: [registries_no_auth_schema, registries_token_schema, registries_password_schema,
                      registries_oidc_schema]
          },
          "composer-repository" => {
            type: "composer_repository",
            url: "registry",
            schemas: [registries_no_auth_schema, registries_password_schema, registries_oidc_schema]
          },
          "git" => {
            type: "git_source",
            url: "host",
            schemas: [registries_no_auth_schema, registries_password_schema, registries_oidc_schema]
          },
          "nuget-feed" => {
            type: "nuget_feed",
            url: "url",
            schemas: [registries_no_auth_schema, registries_token_schema, registries_password_schema,
                      registries_oidc_schema]
          },
          "python-index" => {
            type: "python_index",
            url: "index-url",
            schemas: [registries_no_auth_schema, registries_token_schema, registries_password_schema,
                      registries_oidc_schema]
          },
          "rubygems-server" => {
            type: "rubygems_server",
            url: "host",
            schemas: [registries_no_auth_schema, registries_token_schema, registries_password_schema,
                      registries_oidc_schema]
          },
          "terraform-registry" => {
            type: "terraform_registry",
            url: "host",
            schemas: [registries_no_auth_schema, registries_token_schema, registries_oidc_schema]
          },
          "hex-organization" => {
            type: "hex_organization",
            schemas: [registries_key_schema]
          },
          "hex-repository" => {
            type: "hex_repository",
            schemas: [registries_hex_schema, registries_oidc_schema]
          }
        }
      end

      # :reek:DuplicateMethodCall

      # Registry value transformers
      #
      # @return [Hash]
      def transformers
        @transformers ||= {
          "default" => ->(registry, mapped_type) { transform_default(registry, mapped_type) },
          "git" => ->(registry, _mapped_type) { transform_git(registry) },
          "hex-organizations" => lambda do |registry, mapped_type|
            {
              "type" => mapped_type[:type],
              "organization" => registry[:organization],
              "token" => registry[:key]
            }
          end,
          "hex-repository" => lambda do |registry, mapped_type|
            {
              "type" => mapped_type[:type],
              **registry.except(:type, :"oidc-provider").transform_keys { |key| key.to_s.tr("-", "_") },
              **registry.slice(:"oidc-provider").transform_keys(&:to_s)
            }
          end,
          "nuget-feed" => lambda do |registry, mapped_type|
            transformers["default"].call(registry, mapped_type)
          end,
          "python-index" => lambda do |registry, mapped_type|
            transform_python(registry, mapped_type)
          end
        }
      end

      def transform_default(registry, mapped_type)
        registry_type = registry[:type]
        registry_url = registry[:url]
        transformed = {
          "type" => mapped_type[:type],
          mapped_type[:url] => strip_protocol(registry_type, registry_url),
          **registry.except(:type, :url).transform_keys(&:to_s)
        }
        is_oidc = oidc_registry?(registry)
        if is_oidc && %w[npm-registry docker-registry terraform-registry].include?(registry_type)
          transformed["oidc-url"] = registry_url
        elsif registry_type == "nuget-feed" && !is_oidc
          transformed["host"] = url_host(registry_url)
        end
        transformed
      end

      def transform_python(registry, mapped_type)
        transformed = {
          "type" => mapped_type[:type],
          "replaces-base" => registry[:"replaces-base"] || false,
          mapped_type[:url] => registry[:url]
        }
        return transformed.merge("oidc-provider" => registry[:"oidc-provider"]) if registry.key?(:"oidc-provider")

        transformed.merge("token" => registry[:token] || "#{registry[:username]}:#{registry[:password]}")
      end

      def transform_git(registry)
        transformed = transform_default(registry, type_mapping.fetch("git"))
        return transformed unless transformed.key?("oidc-provider")

        transformed.merge(
          "host" => URI.parse(registry[:url]).host&.downcase,
          "oidc-url" => registry[:url]
        )
      rescue URI::InvalidURIError
        raise Schemas::ValidationError, "Invalid URL for OIDC Git registry"
      end
    end
  end
end
