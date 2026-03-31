# frozen_string_literal: true

# Schema migration tracker for background migrations
#
# Uses a separate table from the standard `schema_migrations` to independently
# track which background migrations have been executed.
class BackgroundSchemaMigration < ActiveRecord::SchemaMigration
  # @return [String]
  def table_name
    "background_schema_migrations"
  end
end
