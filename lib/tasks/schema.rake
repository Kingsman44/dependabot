# frozen_string_literal: true

namespace :schema do
  desc "Validate configuration file json schema definition"
  task validate: :environment do
    schema = File.read(Rails.root.join("config/schemas/configuration.schema.json").to_s)
    metaschema = JSON::Validator.validator_for_name("draft6").metaschema

    JSON::Validator.validate!(metaschema, schema)
  end
end
