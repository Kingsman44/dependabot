# frozen_string_literal: true

describe BackgroundSchemaMigration do
  subject(:schema_migration) { described_class.new(ActiveRecord::Base.connection_pool) }

  it "uses the background_schema_migrations table" do
    expect(schema_migration.table_name).to eq("background_schema_migrations")
  end
end
