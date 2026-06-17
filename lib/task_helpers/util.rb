# frozen_string_literal: true

require_relative "release/version_helper"

module Util
  VERSION_FORMAT_PATTERN = "%M.%m.%p%s"
  CLEAN_SEMVER_PATTERN = "%M.%m.%p"
  VERSION_REGEX = /(\d+\.\d+\.\d+(-alpha\.\d+)?)/

  # Gitlab client
  #
  # @return [Gitlab::Client]
  def gitlab
    @gitlab ||= Gitlab.client(
      endpoint: "https://gitlab.com/api/v4",
      private_token: ENV["GITLAB_ACCESS_TOKEN"]
    )
  end

  # Logger instance
  #
  # @return [Logger]
  def logger
    @logger ||= Logger.new($stdout)
  end

  # Log message with level
  #
  # @param [Symbol] level
  # @param [String] message
  def log(level, message)
    logger.send(level, message)
  end

  # Log error
  #
  # @param [Exception] error
  def log_error(error)
    logger.error("Error: #{error.message}")
  end

  def semver_component(version_from, version_to)
    Release::VersionHelper.diff(version_from: version_from, version_to: version_to)
  end
end
