# frozen_string_literal: true

namespace :dependabot do
  namespace :schemas do
    desc "Update updater schemas from upstream Dependabot source"
    task(update: :environment) do
      require "dependabot/updater/schema_updater"
      require "dependabot/updater/upstream_schema_sources"

      Dependabot::Updater::SchemaUpdater.call
      puts "Updater schemas updated"
    end

    desc "Update GitHub GraphQL schema"
    task(update_github_schema: :environment) do
      GraphQL::Client.dump_schema(Github::GraphqlHelper::HTTPAdapter, "config/schemas/github/github_schema.json")
    end
  end
end
