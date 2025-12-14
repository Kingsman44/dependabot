# frozen_string_literal: true

describe BackgroundMigrationJob, type: :job do
  subject(:job) { described_class }

  let(:migrations_path) { "db/migrate" }
  let(:migrator) { instance_double(Mongoid::Migrator, migrate: nil) }

  let(:pending_migrations) { [1, 2] }

  before do
    allow(Mongoid::Migrator).to receive(:new)
      .with(:up, migrations_path, background_migration: true)
      .and_return(migrator)
  end

  it "queues job in low queue" do
    expect { job.perform_later }.to have_enqueued_job(described_class).on_queue("low")
  end

  it "performs migrations" do
    job.perform_now

    expect(migrator).to have_received(:migrate)
  end
end
