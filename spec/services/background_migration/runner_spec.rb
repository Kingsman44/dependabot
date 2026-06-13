# frozen_string_literal: true

describe BackgroundMigration::Runner do
  subject(:runner) { described_class }

  let(:migration_context) { instance_double(ActiveRecord::MigrationContext, migrate: nil) }
  let(:background_schema_migration) { instance_double(BackgroundSchemaMigration) }

  before do
    allow(ActiveRecord::MigrationContext).to receive(:new).and_return(migration_context)
    allow(BackgroundSchemaMigration).to receive(:new).and_return(background_schema_migration)
  end

  it "executes pending background migrations" do
    runner.call

    expect(migration_context).to have_received(:migrate)
    expect(BackgroundSchemaMigration).to have_received(:new).with(ActiveRecord::Base.connection_pool)
    expect(ActiveRecord::MigrationContext).to have_received(:new).with(
      Rails.root.join("db/background_migrate").to_s,
      background_schema_migration
    )
  end
end
