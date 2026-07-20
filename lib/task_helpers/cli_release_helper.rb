# frozen_string_literal: true

require_relative "util"

class CliReleaseHelper
  VERSION_FILE = "src/version.ts"
  CLI_PROJECT = "dependabot-gitlab/dbot-cli"
  DEFAULT_BRANCH = "main"

  def self.call
    new.update
  end

  def update
    logger.info("Updating cli default app version")

    logger.info(" creating branch #{update_branch_name}")
    gitlab.create_branch(CLI_PROJECT, update_branch_name, DEFAULT_BRANCH)

    logger.info(" creating commit on branch #{update_branch_name}")
    gitlab.create_commit(CLI_PROJECT,
                         update_branch_name,
                         "Update dependabot-gitlab version to #{current_app_version}\n\nchangelog: dependency",
                         update_actions)

    logger.info(" creating merge request")
    gitlab.create_merge_request(CLI_PROJECT,
                                "Update dependabot-gitlab version to #{current_app_version}",
                                source_branch: update_branch_name,
                                target_branch: DEFAULT_BRANCH,
                                remove_source_branch: true)
  end

  private

  include Util

  attr_reader :version, :branch

  # Branch name
  #
  # @return [String]
  def update_branch_name
    @update_branch_name ||= "update-app-version-to-#{current_app_version}"
  end

  # App version currently defined in standalone repo
  #
  # @return [String]
  def current_cli_used_version
    @current_cli_used_version ||= version_file.match(/APP_VERSION = "(?<ver>\S+)"/m)[:ver]
  end

  # Files to update app version numbers
  #
  # @return [Hash]
  def version_file
    @version_file ||= gitlab.file_contents(CLI_PROJECT, VERSION_FILE, DEFAULT_BRANCH)
  end

  # Current version of the app
  #
  # @return [String]
  def current_app_version
    @current_app_version ||= File.read("VERSION").strip
  end

  # Updated files
  #
  # @return [Array<Hash>]
  def update_actions
    [{
      action: "update",
      file_path: VERSION_FILE,
      content: version_file.gsub(current_cli_used_version, current_app_version)
    }]
  end
end
