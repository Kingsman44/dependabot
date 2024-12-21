# frozen_string_literal: true

require "tmpdir"

module Dependabot
  class JobJsonCreator < ApplicationService
    def initialize(package_manager:, project_name:, directory:, branch:, allowed_updates:)
      @package_manager = package_manager
      @project_name = project_name
      @directory = directory
      @branch = branch
      @allowed_updates = allowed_updates
    end

    def call
      dir = File.join(Dir.tmpdir, project_name).tap { |path| FileUtils.mkdir_p(path) }

      File.join(dir, "job.json").tap do |path|
        File.write(path, job.to_json)
        log(:debug, "Created dependabot job json in '#{path}'")
      end
    end

    private

    attr_reader :package_manager, :project_name, :directory, :branch, :allowed_updates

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
            provider: "gitlab",
            repo: project_name,
            directory: directory,
            branch: branch
          }
        }
      }
    end
  end
end
