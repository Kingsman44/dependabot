# frozen_string_literal: true

require "open-uri"

module Dependabot
  module Updater
    class UpstreamSchemaSources
      CLI_REF = "v1.87.0"

      SOURCES = {
        core_job_model: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/job.rb"],
        core_pull_request_model: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/pull_request.rb"],
        core_file_fetcher_command: ["dependabot/dependabot-core", :core,
                                    "updater/lib/dependabot/file_fetcher_command.rb"],
        core_environment: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/environment.rb"],
        core_api_client: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/api_client.rb"],
        core_job_fixture: ["dependabot/dependabot-core", :core,
                           "updater/spec/fixtures/job_definitions/bundler/version_updates/pull_request_simple.yaml"],
        cli_job_model: ["dependabot/cli", :cli, "internal/model/job.go"],
        cli_update_model: ["dependabot/cli", :cli, "internal/model/update.go"]
      }.freeze

      def self.omnibus_version(lockfile = Rails.root.join("Gemfile.lock").read)
        lockfile[/^    dependabot-omnibus \(([^)]+)\)$/, 1] || raise("dependabot-omnibus missing from Gemfile.lock")
      end

      def initialize(omnibus_version: self.class.omnibus_version, cli_ref: CLI_REF)
        @core_ref = "v#{omnibus_version}"
        @cli_ref = cli_ref
      end

      def fetch(name)
        URI.parse(url(name)).open(&:read)
      end

      def url(name)
        repo, ref_name, path = SOURCES.fetch(name)
        source_ref = { core: core_ref, cli: cli_ref }.fetch(ref_name)
        "https://raw.githubusercontent.com/#{repo}/#{source_ref}/#{path}"
      end

      private

      attr_reader :core_ref, :cli_ref
    end
  end
end
