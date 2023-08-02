# frozen_string_literal: true

describe BackgroundMigrationJob, type: :job do
  include ActiveJob::TestHelper

  subject(:job) { described_class }

  let(:migrations_path) { Rails.root.join("db/migrate/background") }
  let(:migrator) { instance_double(Mongoid::Migrator, migrate: nil) }

  let(:migrations) { [1, 2] }
  let(:migrated) { [1] }

  before do
    allow(Mongoid::Migrator).to receive(:new)
      .with(:up, migrations_path, background_migration: true)
      .and_return(migrator)

    allow(migrator).to receive(:migrations) { migrations }
    allow(migrator).to receive(:migrated) { migrated }
  end

  it "queues job in hooks queue" do
    expect { job.perform_later }.to have_enqueued_job(job).on_queue("low")
  end

  context "with pending migrations" do
    it "performs migrations" do
      perform_enqueued_jobs { job.perform_later }

      expect(migrator).to have_received(:migrate)
    end
  end

  context "without pending migrations" do
    let(:migrated) { [1, 2] }

    it "skips migrations" do
      perform_enqueued_jobs { job.perform_later }

      expect(migrator).not_to have_received(:migrate)
    end
  end
end
