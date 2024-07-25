# frozen_string_literal: true

require "yaml"
require "pathname"

module Dependabot
  module Options
    # :reek:MissingSafeMethod

    # All options contained in dependabot configuration file
    #
    class All
      include ApplicationHelper
      include OptionsHelper

      # @param [String] config dependabot.yml configuration file
      # @param [String] project name of the project
      def initialize(config, project)
        @config = config
        @project = project
        @config_filename = Pathname.new(DependabotConfig.config_filename).basename.to_s
      end

      delegate :config_base_filename, to: DependabotConfig

      # Transform dependabot configuration file into options
      #
      # @return [Hash]
      def transform
        validate!(merged_config)

        {
          forked: yml[:fork],
          registries: Registries.new(merged_config[:registries]).transform,
          updates: merged_config[:updates].flat_map { |configuration| config_entries(configuration) }
        }.compact
      end

      private

      attr_reader :config, :project, :config_filename

      # Parsed dependabot yml config
      #
      # @return [Hash<Symbol, Object>]
      def yml
        @yml ||= YAML.safe_load(config, symbolize_names: true)
      end

      # Base configuration if exists
      #
      # @return [Hash]
      def base_config
        @base_config ||= begin
          return {} unless config_base_filename && File.exist?(config_base_filename)

          base = YAML.load_file(config_base_filename, symbolize_names: true)
          return {} unless base
          return base if base[:updates].nil? || base[:updates].is_a?(Hash)

          raise(Schemas::ValidationError,
                "`updates` key in base configuration `#{config_base_filename}` must be a map!")
        end
      end

      # Configuration entry
      #
      # @param [Hash] configuration
      # @return [Array<Hash>]
      def config_entries(configuration)
        directories = configuration[:directories] || [configuration[:directory]]

        directories.map do |directory|
          {
            fork: yml[:fork],
            **Main.new(project, configuration, yml[:registries], directory).transform,
            **Branch.new(configuration).transform,
            **CommitMessage.new(configuration).transform,
            **AuthorDetails.new(configuration).transform,
            **Rules.new(configuration).transform,
            **AutoMerge.new(configuration).transform,
            **Rebase.new(configuration).transform,
            **VulnerabilityAlerts.new(yml, configuration).transform,
            **DependencyGroups.new(configuration).transform
          }.compact
        end
      end

      # Complete merged configuration
      #
      # @return [Hash]
      def merged_config
        @merged_config ||= base_config.deep_merge({
          **yml.except(:updates),
          updates: yml[:updates].map do |entry|
            (base_config[:updates] || {}).deep_merge(yml[:"update-options"] || {}).deep_merge(entry)
          end
        })
      end

      # Validate data against schema
      #
      # @param [Hash] config
      # @return [void]
      def validate!(config)
        schema = JSONSchemer.schema(Schemas.configuration_schema, formats: { "hours" => Schemas.hours_format })
        result = Schemas::ValidationResult.new(schema.validate(config))
        return if result.success?

        raise(Schemas::ValidationError, "Validation for #{config_filename} failed:\n#{result.error_message}")
      end
    end
  end
end
