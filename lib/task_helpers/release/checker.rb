# frozen_string_literal: true

require "yaml"
require_relative "base"

class Gitlab::Client # rubocop:disable Style/ClassAndModuleChildren
  module Projects
    def feature_flags(id, options = {})
      get("/projects/#{url_encode id}/feature_flags", query: options)
    end
  end
end

module Release
  class Checker < Base
    def initialize
      super("major") # gitlab requires a version to get potential changelog and changes
    end

    # Check if release contains breaking changes
    #
    # @return [Boolean]
    def breaking_changes?
      changelog.include?(changelog_categories[:breaking])
    end

    # Automated version bump enabled
    #
    # @return [Boolean]
    def auto_version_bump_enabled?
      gitlab
        .feature_flags("dependabot-gitlab/dependabot")
        .find { |flag| flag.name == "auto-release" }
        .active
    end

    private

    # Changelog categories
    #
    # @return [Hash]
    def changelog_categories
      YAML.load_file(Rails.root.join(".gitlab/changelog_config.yml").to_s, symbolize_names: true)[:categories]
    end
  end
end
