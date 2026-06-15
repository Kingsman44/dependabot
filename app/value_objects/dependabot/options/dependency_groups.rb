# frozen_string_literal: true

module Dependabot
  module Options
    # Dependency group related options
    #
    class DependencyGroups < OptionsBase
      # Transform dependency update groups options
      #
      # @return [Hash]
      def transform
        groups = opts[:groups]
        return {} unless groups

        { groups: groups.map { |name, rules| dependency_group(name, rules) } }
      end

      private

      # Build dependency group in updater job format.
      #
      # @param [String, Symbol] name
      # @param [Hash] rules
      # @return [Hash]
      def dependency_group(name, rules)
        transformed_rules = rules.transform_keys { |key| key.to_s.tr("-", "_").to_sym }

        {
          name: name.to_s,
          rules: transformed_rules.except(:applies_to),
          applies_to: transformed_rules[:applies_to] || "version-updates"
        }
      end
    end
  end
end
