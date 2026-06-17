# frozen_string_literal: true

require_relative "../util"
require_relative "version_helper"

module Release
  class Base
    def initialize(version)
      @version_file_name = "VERSION"
      @version = version
    end

    # Log changes in new release
    #
    # @return [String]
    def changelog
      @changelog ||= gitlab
                     .get_changelog("dependabot-gitlab/dependabot", ref_to, trailer: "changelog", from: "v#{ref_from}")
                     .notes
    end

    private

    include Util

    attr_reader :version_file_name, :version

    # Version file contents
    #
    # @return [String]
    def version_file_contents
      @version_file_contents ||= File.read(version_file_name)
    end

    # Current version
    #
    # @return [String]
    def ref_from
      @ref_from ||= version_file_contents.strip
    end

    # New version
    #
    # @return [SemVer]
    def ref_to
      VersionHelper.new(version, ref_from).new_version
    end
  end
end
