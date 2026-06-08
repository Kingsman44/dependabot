# frozen_string_literal: true

require "open-uri"

module Dependabot
  module Updater
    class UpstreamSchemaSources
      SOURCES = {
        core_job_model: ["dependabot/dependabot-core", "updater/lib/dependabot/job.rb"],
        core_pull_request_model: ["dependabot/dependabot-core", "updater/lib/dependabot/pull_request.rb"],
        core_file_fetcher_command: ["dependabot/dependabot-core", "updater/lib/dependabot/file_fetcher_command.rb"],
        core_environment: ["dependabot/dependabot-core", "updater/lib/dependabot/environment.rb"],
        core_api_client: ["dependabot/dependabot-core", "updater/lib/dependabot/api_client.rb"],
        core_job_fixture: ["dependabot/dependabot-core",
                           "updater/spec/fixtures/job_definitions/bundler/version_updates/pull_request_simple.yaml"]
      }.freeze

      def self.omnibus_version(lockfile = Rails.root.join("Gemfile.lock").read)
        lockfile[/^    dependabot-omnibus \(([^)]+)\)$/, 1] || raise("dependabot-omnibus missing from Gemfile.lock")
      end

      def initialize(omnibus_version: self.class.omnibus_version)
        @core_ref = "v#{omnibus_version}"
      end

      def fetch(name)
        URI.parse(url(name)).open(&:read)
      end

      def url(name)
        repo, path = SOURCES.fetch(name)
        "https://raw.githubusercontent.com/#{repo}/#{core_ref}/#{path}"
      end

      private

      attr_reader :core_ref
    end
  end
end
