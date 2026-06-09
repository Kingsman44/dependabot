# frozen_string_literal: true

module Dependabot
  module Updater
    class GoModelSchemaBuilder < ApplicationService
      SIMPLE_TYPES = {
        "string" => { "type" => "string" },
        "bool" => { "type" => "boolean" },
        "int" => { "type" => "integer" },
        "int8" => { "type" => "integer" },
        "any" => {}
      }.freeze

      def initialize(source:)
        @source = source
      end

      def call
        self
      end

      def struct_schema(name)
        {
          "type" => "object",
          "additionalProperties" => false,
          "properties" => struct_fields(name).to_h do |field|
            [field.fetch(:json_name), schema_for_type(field.fetch(:type))]
          end
        }
      end

      def struct_json_keys(name)
        struct_fields(name).map { |field| field.fetch(:json_name) }
      end

      private

      attr_reader :source

      def struct_fields(name)
        body = source[/type #{Regexp.escape(name)} struct \{(.*?)^\}/m, 1]
        return [] unless body

        body.lines.filter_map { |line| parse_field(line) }
      end

      def parse_field(line)
        match = line.match(/^\s*(\w+)\s+(.+?)\s+`json:"([^"]+)"/)
        return unless match

        json_name = match[3].split(",").first
        return if json_name == "-"

        { name: match[1], type: match[2].strip, json_name: json_name }
      end

      def schema_for_type(type)
        return nullable_schema(schema_for_type(type.delete_prefix("*"))) if type.start_with?("*")
        return array_schema(type.delete_prefix("[]")) if type.start_with?("[]")
        return map_schema(type) if type.start_with?("map[")
        return SIMPLE_TYPES.fetch(type) if SIMPLE_TYPES.key?(type)

        schema_for_named_type(type)
      end

      def schema_for_named_type(type)
        alias_type = aliases[type]
        return schema_for_type(alias_type) if alias_type
        return struct_schema(type) if source.match?(/^type #{Regexp.escape(type)} struct \{/)

        {}
      end

      def aliases
        @aliases ||= source.scan(/^type (\w+) ([^\n{]+)$/).to_h do |name, type|
          [name, type.strip]
        end
      end

      def array_schema(type)
        { "type" => "array", "items" => schema_for_type(type) }
      end

      def map_schema(type)
        value_type = type[/map\[[^\]]+\](.+)/, 1]&.strip
        schema = { "type" => "object", "additionalProperties" => true }
        schema["additionalProperties"] = schema_for_type(value_type) if value_type && value_type != "any"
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
