# frozen_string_literal: true

require "dependabot/config/ignore_condition"
require "dependabot/config/update_config"

module Gitlab
  module MergeRequest
    module Utils
      class AutoMergeResolver < ApplicationService
        def initialize(config_entry:, dependencies:, vulnerable: false)
          @config_entry = config_entry
          @dependencies = dependencies
          @vulnerable = vulnerable
        end

        def call
          return false unless auto_merge_rules

          allow_auto_merge? && !ignore_auto_merge?
        end

        private

        attr_reader :config_entry, :dependencies, :vulnerable

        def type_matchers
          @type_matchers ||= {
            "all" => ->(_) { true },
            "direct" => ->(dependency) { dependency.top_level? },
            "indirect" => ->(dependency) { !dependency.top_level? },
            "production" => ->(dependency) { dependency.production? },
            "development" => ->(dependency) { !dependency.production? },
            "security" => ->(_) { vulnerable }
          }
        end

        def auto_merge_rules
          config_entry[:auto_merge]
        end

        def allow_auto_merge?
          return true unless auto_merge_rules[:allow]

          rules_satisfied?(auto_merge_rules[:allow])
        end

        def ignore_auto_merge?
          return false unless auto_merge_rules[:ignore]

          rules_satisfied?(auto_merge_rules[:ignore])
        end

        def rules_satisfied?(rules)
          dependencies.any? do |dependency|
            rules.any? { |rule| rule_satisfied?(dependency, rule) }
          end
        end

        def rule_satisfied?(dependency, rule)
          name_matches?(dependency.name, rule[:dependency_name] || "*") &&
            type_matches?(dependency, rule[:dependency_type] || "all") &&
            update_matches?(dependency, rule)
        end

        def name_matches?(dependency_name, rule_name)
          Dependabot::Config::UpdateConfig.wildcard_match?(rule_name, dependency_name)
        end

        def type_matches?(dependency, rule_type)
          matcher = type_matchers[rule_type]
          matcher ? matcher.call(dependency) : false
        end

        def update_matches?(dependency, rule)
          condition_rule = rule.merge(dependency_name: rule[:dependency_name] || "*").except(:dependency_type)
          Dependabot::Config::UpdateConfig
            .new(ignore_conditions: [Dependabot::Config::IgnoreCondition.new(**condition_rule)])
            .ignored_versions_for(previous(dependency))
            .any? do |condition|
              requirement_class.new(condition).satisfied_by?(version_class.new(dependency.version))
            end
        end

        def previous(dependency)
          Dependabot::Dependency.new(
            name: dependency.name,
            package_manager: package_manager,
            version: dependency.previous_version,
            requirements: dependency.previous_requirements
          )
        end

        def requirement_class
          Dependabot::Utils.requirement_class_for_package_manager(package_manager)
        end

        def version_class
          Dependabot::Utils.version_class_for_package_manager(package_manager)
        end

        def package_manager
          config_entry.fetch(:package_manager)
        end
      end
    end
  end
end
