# frozen_string_literal: true

require "tmpdir"

module Dependabot
  class JobJsonCreator < ApplicationService
    def initialize(package_manager:, source:, allowed_updates:)
      @package_manager = package_manager
      @source = source
      @allowed_updates = allowed_updates
    end

    def call
      dir = File.join(Dir.tmpdir, repo).tap { |path| FileUtils.mkdir_p(path) }

      File.join(dir, "job.json").tap do |path|
        File.write(path, job.to_json)
        log(:debug, "Created dependabot job json in '#{path}'")
      end
    end

    private

    attr_reader :package_manager, :source, :allowed_updates

    delegate :provider, :repo, :directory, :branch, to: :source

    # Contents of job.json
    #
    # @return [Hash]
    def job
      {
        job: {
          "allowed-updates": allowed_updates,
          "package-manager": package_manager,
          experiments: {
            nuget_native_updater: true
          },
          source: {
            provider: provider,
            repo: repo,
            directory: directory,
            branch: branch
          }
        }
      }
    end
  end
end
