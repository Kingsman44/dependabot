# frozen_string_literal: true

require "base64"
require "octokit"

module Dependabot
  module Schema
    class UpstreamSources
      CLI_REF = "v1.87.0"

      SOURCES = {
        core_job_model: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/job.rb"],
        core_job_definition: ["dependabot/dependabot-core", :core, "updater/lib/dependabot/job/definition.rb"],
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
        repo, source_ref, path = source(name)

        Base64.decode64(client.contents(repo, path: path, ref: source_ref).content)
      end

      private

      attr_reader :core_ref, :cli_ref

      def client
        @client ||= Octokit::Client.new(**client_options)
      end

      def client_options
        token = github_token
        return {} unless token

        { access_token: token }
      end

      def github_token
        ENV.values_at("GITHUB_TOKEN", "GH_TOKEN").find { |token| token.to_s.strip != "" }
      end

      def source(name)
        repo, ref_name, path = SOURCES.fetch(name)

        [repo, source_ref(ref_name), path]
      end

      def source_ref(ref_name)
        { core: core_ref, cli: cli_ref }.fetch(ref_name)
      end
    end
  end
end
