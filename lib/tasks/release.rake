# frozen_string_literal: true

require "gitlab"
require "semver"
require "git"

require_relative "../task_helpers/release/creator"
require_relative "../task_helpers/release/checker"
require_relative "../task_helpers/chart_release_helper"
require_relative "../task_helpers/standalone_release_helper"
require_relative "../task_helpers/cli_release_helper"
require_relative "../task_helpers/changelog_helper"

# rubocop:disable Rails/RakeEnvironment
namespace :release do
  desc "Create new release tag"
  task(:app, %i[version dry_run]) do |_task, args|
    release_creator = Release::Creator.new(args[:version])
    next release_creator.print_changelog if args[:dry_run]

    release_creator.create_new_release
  end

  desc "Update app version in helm chart"
  task(:chart) do
    ChartReleaseHelper.call
  end

  desc "Update app version in standalone repo and create release tag"
  task(:standalone) do
    StandaloneReleaseHelper.call
  end

  desc "Update app version in cli repo"
  task(:cli) do
    CliReleaseHelper.call
  end

  desc "Update changelog and closed issues"
  task(:changelog, %i[version changelog_file]) do |_task, args|
    changelog_helper = ChangelogHelper.new(args[:version], args[:changelog_file])

    changelog_helper.update_changelog
    changelog_helper.update_issues
  end

  desc "Check if release contains breaking changes"
  task(:check_auto_version_bump, [:version_component]) do |_task, args|
    version_component = args[:version_component]
    checker = Release::Checker.new

    if ENV["MANUAL_VERSION_BUMP"] == "true"
      puts "Not an automated release! Skipping auto version bump check!"
      exit 0
    end

    if checker.breaking_changes? && version_component != "major"
      puts "Breaking changes detected for non-major version bump! Skipping!"
      exit 1
    end

    unless checker.auto_version_bump_enabled?
      puts "Auto version bump is disabled! Skipping!"
      exit 1
    end

    puts "Automated version bump enabled and no breaking changes detected. Updating version!"
  end
end
# rubocop:enable Rails/RakeEnvironment
