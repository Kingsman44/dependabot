# frozen_string_literal: true

require "dependabot/dependency_group"

module Gitlab
  module MergeRequest
    class DependencyGroup
      def initialize(change:, config_entry:)
        @change = change
        @config_entry = config_entry
      end

      def self.build(change:, config_entry:)
        new(change: change, config_entry: config_entry).build
      end

      def build
        return unless change.dependency_group_name

        Dependabot::DependencyGroup.new(
          name: change.dependency_group_name,
          rules: group_config[:rules].transform_keys(&:to_s),
          applies_to: group_config[:applies_to]
        )
      end

      private

      attr_reader :change, :config_entry

      # Group configuration
      #
      # @return [Hash]
      def group_config
        @group_config ||= config_entry[:groups].find do |group|
          group[:name] == change.dependency_group_name || change.dependency_group_name.start_with?("#{group[:name]}/")
        end
      end
    end
  end
end
