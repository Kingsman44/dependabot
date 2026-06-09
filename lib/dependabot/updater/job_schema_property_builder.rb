# frozen_string_literal: true

module Dependabot
  module Updater
    class JobSchemaPropertyBuilder < ApplicationService
      SERVICE_JOB_KEYS = {
        "enable-beta-ecosystems" => { "type" => "boolean" }
      }.freeze

      NULLABLE_JOB_KEYS = %w[
        debug dependencies exclude-paths repo-private
      ].freeze

      def initialize(cli_properties:)
        @cli_properties = cli_properties
      end

      def call
        self
      end

      def keys
        cli_properties.keys | SERVICE_JOB_KEYS.keys
      end

      def schema(key)
        property_override(key) || SERVICE_JOB_KEYS[key] || cli_properties.fetch(key, {})
      end

      private

      attr_reader :cli_properties

      def property_override(key)
        return nullable_schema(cli_properties.fetch(key, {})) if NULLABLE_JOB_KEYS.include?(key)
        return source_schema if key == "source"
        return commit_message_options_schema if key == "commit-message-options"
        return existing_pull_requests_schema if key == "existing-pull-requests"

        nil
      end

      def source_schema
        schema = cli_properties.fetch("source").deep_dup
        properties = schema.fetch("properties")
        %w[directory directories branch commit hostname api-endpoint].each do |key|
          next unless properties.key?(key)

          properties[key] = nullable_schema(properties.fetch(key))
        end
        schema
      end

      def commit_message_options_schema
        schema = cli_properties.fetch("commit-message-options").deep_dup
        properties = schema.fetch("properties")
        properties["prefix"] = { "type" => %w[string null] }
        properties["prefix-development"] = { "type" => %w[string null] }
        properties["include-scope"] = { "type" => %w[boolean null] }
        nullable_schema(schema)
      end

      def existing_pull_requests_schema
        schema = cli_properties.fetch("existing-pull-requests").deep_dup
        item = schema.fetch("items")
        schema["items"] = { "oneOf" => [item, { "type" => "array", "items" => item }] }
        schema
      end

      def nullable_schema(schema)
        schema = schema.deep_dup
        schema["type"] = Array(schema.fetch("type", "object")) | ["null"]
        schema
      end
    end
  end
end
