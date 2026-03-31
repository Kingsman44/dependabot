# frozen_string_literal: true

require "rails/generators/active_record/migration/migration_generator"

class BackgroundMigrationGenerator < ActiveRecord::Generators::MigrationGenerator
  source_root ActiveRecord::Generators::MigrationGenerator.source_root

  private

  def db_migrate_path
    "db/background_migrate"
  end
end
