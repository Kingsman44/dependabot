# frozen_string_literal: true

require_relative "util"

class StandaloneReleaseHelper
  TEMPLATE = "templates/template.yml"
  README = "README.md"

  PROJECT = "dependabot-gitlab/dependabot-standalone"

  def initialize
    @branch = "main"
  end

  def self.call
    new.update
  end

  def update
    logger.info("Updating dependabot-standalone image version and creating release tag")
    sha = gitlab.create_commit(PROJECT,
                               branch,
                               "Update dependabot-gitlab version to #{current_app_version}\n\nchangelog: dependency",
                               update_actions).id
    gitlab.create_tag(PROJECT, new_standalone_tag, sha)
  end

  private

  include Util

  attr_reader :version, :branch

  # New tag for standalone repo release
  #
  # @return [String]
  def new_standalone_tag
    Release::VersionHelper.new(
      version_from: current_tag,
      semver_component: semver_component(current_standalone_app_version, current_app_version)
    ).new_version.format(Util::CLEAN_SEMVER_PATTERN)
  end

  # App version currently defined in standalone repo
  #
  # @return [String]
  def current_standalone_app_version
    @current_standalone_app_version ||= template.match(/dependabot_gitlab_version:.*?default:\s+(?<tag>\S+)/m)[:tag]
  end

  # Current version of the app
  #
  # @return [String]
  def current_app_version
    @current_app_version ||= File.read("VERSION").strip
  end

  # Current tag of standalone repo
  #
  # @return [String]
  def current_tag
    @current_tag ||= gitlab.tags(PROJECT, order_by: "version", sort: "desc").first.name
  end

  # Files to update app version numbers
  #
  # @return [Hash]
  def template
    @template ||= gitlab.file_contents(PROJECT, TEMPLATE, branch)
  end

  # Standalone repo readme
  #
  # @return [String]
  def readme
    @readme ||= gitlab.file_contents(PROJECT, README, branch)
  end

  # Updated files
  #
  # @return [Array<Hash>]
  def update_actions
    [{
      action: "update",
      file_path: TEMPLATE,
      content: template.gsub(current_standalone_app_version, current_app_version)
    },
     {
       action: "update",
       file_path: README,
       content: readme.gsub(current_standalone_app_version, current_app_version)
     }]
  end
end
