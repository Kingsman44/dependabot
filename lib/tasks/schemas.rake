# frozen_string_literal: true

namespace :dependabot do
  namespace :schemas do
    desc "Update updater schemas from upstream Dependabot source"
    task(update: :environment) do
      require "dependabot/schema/updater"

      Dependabot::Schema::Updater.call
      puts "Updater schemas updated"
    end

    desc "Update GitHub GraphQL schema"
    task(update_github_schema: :environment) do
      GraphQL::Client.dump_schema(Github::GraphqlHelper::HTTPAdapter, "config/schemas/github/github_schema.json")
    end
  end
end
