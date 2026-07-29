# frozen_string_literal: true

require_relative "upstream_sources"
require_relative "go_model_builder"
require_relative "job_property_builder"

module Dependabot
  module Schema
    # Generates several closely-related updater schemas from upstream Dependabot sources.
    # :reek:TooManyMethods
    # rubocop:disable Metrics/ClassLength
    class Updater < ApplicationService
      CALLBACK_METHODS = {
        "close_pull_request" => "close_pull_request",
        "create_pull_request" => "create_pull_request_data",
        "increment_metric" => "increment_metric",
        "mark_as_processed" => "mark_job_as_processed",
        "record_cooldown_meta" => "record_cooldown_meta",
        "record_ecosystem_meta" => "record_ecosystem_meta",
        "record_ecosystem_versions" => "record_ecosystem_versions",
        "record_update_job_error" => "record_update_job_error",
        "record_update_job_unknown_error" => "record_update_job_unknown_error",
        "record_update_job_warning" => "record_update_job_warning",
        "update_dependency_list" => "update_dependency_list",
        "update_pull_request" => "update_pull_request"
      }.freeze

      OPTIONAL_CALLBACK_KEYS = {
        "create_pull_request" => ["dependency-group"],
        "update_pull_request" => ["dependency-group"]
      }.freeze

      CLI_CALLBACK_MODELS = {
        "close_pull_request" => "ClosePullRequest",
        "create_pull_request" => "CreatePullRequest",
        "increment_metric" => "IncrementMetric",
        "mark_as_processed" => "MarkAsProcessed",
        "record_ecosystem_versions" => "RecordEcosystemVersions",
        "record_update_job_error" => "RecordUpdateJobError",
        "record_update_job_unknown_error" => "RecordUpdateJobUnknownError",
        "record_update_job_warning" => "RecordUpdateJobWarning",
        "update_dependency_list" => "UpdateDependencyList",
        "update_pull_request" => "UpdatePullRequest"
      }.freeze

      CALLBACK_PROPERTY_OVERRIDES = {
        "dependency-group" => { "type" => %w[object null], "additionalProperties" => true }
      }.freeze

      ARRAY_DATA_ENDPOINTS = %w[record_cooldown_meta record_ecosystem_meta].freeze

      def initialize(sources: UpstreamSources.new, schema_root: Rails.root.join("config/schemas/dependabot/updater"))
        @sources = sources
        @schema_root = schema_root
      end

      def call
        FileUtils.mkdir_p(schema_root.join("internal_api"))
        write_schema(schema_root.join("job.schema.json"), job_schema)
        write_schema(schema_root.join("internal_api/payload.schema.json"), payload_schema)
        callback_schemas.each do |endpoint, schema|
          write_schema(schema_root.join("internal_api/#{endpoint}.schema.json"), schema)
        end
      end

      private

      attr_reader :sources, :schema_root

      def job_schema
        {
          "$schema" => "https://json-schema.org/draft/2020-12/schema",
          "title" => "Dependabot updater job JSON",
          "type" => "object",
          "required" => ["job"],
          "additionalProperties" => false,
          "properties" => {
            "job" => { "$ref" => "#/$defs/job" },
            "credentials" => {
              "type" => "array",
              "items" => {
                "type" => "object",
                "additionalProperties" => true
              }
            }
          },
          "$defs" => { "job" => generated_job_definition }
        }
      end

      def generated_job_definition
        {
          "type" => "object",
          "required" => required_job_keys,
          "additionalProperties" => false,
          "properties" => permitted_job_keys.index_with { |key| job_property_schema(key) }
        }
      end

      def permitted_job_keys
        (job_source_keys | job_fixture_keys | job_schema_properties.keys).sort
      end

      def job_property_schema(key)
        job_schema_properties.schema(key)
      end

      def job_source_keys
        permitted = core_job_source[/PERMITTED_KEYS.*?%i\((.*?)\)/m, 1].to_s
        permitted.scan(/[a-z_]+/).map { |key| key.tr("_", "-") }
      end

      def job_fixture_keys
        YAML.safe_load(core_job_fixture_source).fetch("job").keys
      end

      def required_job_keys
        fetch_keys = core_job_definition_source.scan(/hash\.fetch\(:([a-z_]+)\)/).flatten
        helper_keys = core_job_definition_source.scan(/required_[a-z_]+\(hash,\s*:([a-z_]+)\)/).flatten

        (fetch_keys | helper_keys)
          .excluding("id")
          .map { |key| key.tr("_", "-") }
          .sort
      end

      def callback_schemas
        CALLBACK_METHODS.to_h do |endpoint, method_name|
          [endpoint, callback_schema(endpoint, callback_data_keys(endpoint, method_name))]
        end
      end

      def callback_schema(endpoint, keys)
        {
          "$schema" => "https://json-schema.org/draft/2020-12/schema",
          "title" => "Dependabot #{endpoint} callback payload",
          "type" => "object",
          "required" => ["data"],
          "additionalProperties" => false,
          "properties" => { "data" => callback_data_schema(endpoint, keys) }
        }
      end

      def callback_data_schema(endpoint, keys)
        return { "type" => "array", "items" => open_object } if ARRAY_DATA_ENDPOINTS.include?(endpoint)

        properties = keys.sort.index_with do |key|
          CALLBACK_PROPERTY_OVERRIDES[key] || cli_callback_properties(endpoint).fetch(key, {})
        end
        {
          "type" => "object",
          "required" => (keys - Array(OPTIONAL_CALLBACK_KEYS[endpoint])).sort,
          "additionalProperties" => false,
          "properties" => properties
        }
      end

      def payload_schema
        {
          "$schema" => "https://json-schema.org/draft/2020-12/schema",
          "title" => "Dependabot internal API callback payload definitions",
          "$defs" => { "object" => open_object }
        }
      end

      def callback_data_keys(endpoint, method_name)
        return [] if ARRAY_DATA_ENDPOINTS.include?(endpoint)

        (extract_upstream_keys(method_name) | cli_callback_keys(endpoint)) - ignored_keys
      end

      def cli_callback_keys(endpoint)
        cli_callback_properties(endpoint).keys
      end

      def cli_callback_properties(endpoint)
        model = CLI_CALLBACK_MODELS[endpoint]
        return {} unless model

        cli_update_schema.struct_schema(model).fetch("properties")
      end

      def extract_upstream_keys(method_name)
        body = method_body(method_name)
        keys = extract_hash_keys(body)
        keys |= extract_hash_keys(method_body("dependency_group_hash")) if body.include?("dependency_group_hash")
        keys
      end

      def method_body(method_name)
        lines = core_api_client_source.lines
        start = lines.index { |line| line.match?(/^\s*def #{Regexp.escape(method_name)}\b/) }
        return "" unless start

        lines[(start + 1)..].take_while { |line| !line.match?(/^\s*(sig|def |private|protected|public)\b/) }.join
      end

      def extract_hash_keys(source)
        source.scan(/["']([a-z0-9_-]+)["']\s*=>|["']([a-z0-9_-]+)["']\s*:|\b([a-z_]+):|\[["']([a-z0-9_-]+)["']\]/)
              .flatten
              .compact
              .uniq
      end

      def ignored_keys
        %w[
          Authorization Content-Type affected-versions body config cooldown data dependency-name directory ecosystem
          ecosystem_name error_details error_type file groups job_id kind language max_raw_version max_version message
          metadata min_raw_version min_version name package-manager package_manager path previous-requirements
          previous-version query raw_constraint raw_version removed requirement requirements source version
          warn_description warn_title warn_type
        ]
      end

      def open_object
        { "type" => "object", "additionalProperties" => true }
      end

      def core_job_source
        @core_job_source ||= sources.fetch(:core_job_model)
      end

      def core_job_definition_source
        @core_job_definition_source ||= sources.fetch(:core_job_definition)
      end

      def core_api_client_source
        @core_api_client_source ||= sources.fetch(:core_api_client)
      end

      def core_job_fixture_source
        @core_job_fixture_source ||= sources.fetch(:core_job_fixture)
      end

      def job_schema_properties
        @job_schema_properties ||= JobPropertyBuilder.new(cli_properties: cli_job_properties)
      end

      def cli_job_properties
        @cli_job_properties ||= cli_job_schema.struct_schema("Job").fetch("properties")
      end

      def cli_job_schema
        @cli_job_schema ||= GoModelBuilder.new(source: sources.fetch(:cli_job_model))
      end

      def cli_update_schema
        @cli_update_schema ||= GoModelBuilder.new(source: sources.fetch(:cli_update_model))
      end

      def write_schema(path, schema)
        path.write("#{JSON.pretty_generate(schema)}\n")
      end
    end
    # rubocop:enable Metrics/ClassLength
  end
end
