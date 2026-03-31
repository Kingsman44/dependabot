# frozen_string_literal: true

describe BackgroundMigration::Runner, :integration do
  subject(:runner) { described_class }

  it "executes pending background migrations" do
    expect { runner.call }.not_to raise_error
  end

  it "creates background_schema_migrations table" do
    runner.call

    expect(ActiveRecord::Base.connection.table_exists?("background_schema_migrations")).to be(true)
  end

  it "records executed migration versions" do
    runner.call

    schema_migration = BackgroundSchemaMigration.new(ActiveRecord::Base.connection_pool)
    versions = schema_migration.integer_versions

    expect(versions).not_to be_empty
  end

  it "is idempotent" do
    runner.call

    expect { runner.call }.not_to raise_error
  end
end
