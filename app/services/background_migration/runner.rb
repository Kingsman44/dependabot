# frozen_string_literal: true

module BackgroundMigration
  # Discovers and executes pending background migrations from db/background_migrate/
  #
  # Reuses Rails' MigrationContext with a custom BackgroundSchemaMigration tracker
  # to provide the same migration infrastructure (discovery, ordering, version tracking,
  # advisory locking) but with independent state from regular schema migrations.
  class Runner < ApplicationService
    # @return [void]
    def call
      context = ActiveRecord::MigrationContext.new(
        migrations_path,
        schema_migration
      )

      context.migrate
    end

    private

    # @return [String]
    def migrations_path
      Rails.root.join("db/background_migrate").to_s
    end

    # @return [BackgroundSchemaMigration]
    def schema_migration
      BackgroundSchemaMigration.new(ActiveRecord::Base.connection_pool)
    end
  end
end
