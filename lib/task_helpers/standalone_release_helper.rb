# frozen_string_literal: true

require_relative "util"

class StandaloneReleaseHelper
  CI_FILE = ".gitlab-ci.yml"
  TEMPLATE_FILE = "templates/template.yml"
  README = "README.md"

  PROJECT = "dependabot-gitlab/dependabot-standalone"

  def initialize(version)
    @ver = SemVer.parse(version)
    @branch = "main"
  end

  def self.call(version)
    new(version).update
  end

  def update
    logger.info("Updating dependabot-standalone image version")

    gitlab.create_commit(PROJECT,
                         branch,
                         "Update dependabot-gitlab version to #{version}\n\nchangelog: dependency",
                         update_actions)

    gitlab.create_tag(PROJECT, semver_version, "main")
  end

  private

  include Util

  attr_reader :ver, :branch

  # Version number
  #
  # @return [String]
  def version
    @version ||= ver.format(VERSION_FORMAT_PATTERN)
  end

  # Semver compatible version
  #
  # @return [String]
  def semver_version
    @semver_version ||= ver.format("%M.%m.%p")
  end

  # Version currently defined
  #
  # @return [String]
  def current_version
    @current_version ||= updateable_files[CI_FILE].match(/DEPENDABOT_GITLAB_VERSION: (?<tag>\S+)/)[:tag]
  end

  # Files to update app version numbers
  #
  # @return [Hash]
  def updateable_files
    @updateable_files ||= {
      CI_FILE => gitlab.file_contents(PROJECT, CI_FILE, branch),
      TEMPLATE_FILE => gitlab.file_contents(PROJECT, TEMPLATE_FILE, branch),
      README => gitlab.file_contents(PROJECT, README, branch)
    }
  end

  # Updated files
  #
  # @return [Hash]
  def update_actions
    updateable_files.map do |path, file|
      {
        action: "update",
        file_path: path,
        content: file.gsub(current_version, path == README ? semver_version : version)
      }
    end
  end
end
