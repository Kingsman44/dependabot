# frozen_string_literal: true

require "rails/generators"
require_relative "../../lib/generators/background_migration/background_migration_generator"

RSpec.describe BackgroundMigrationGenerator do
  let(:tmp_dir) { Rails.root.join("tmp/generators") }
  let(:migration_dir) { tmp_dir.join("db/background_migrate") }

  before do
    FileUtils.rm_rf(tmp_dir)
    FileUtils.mkdir_p(tmp_dir)
  end

  after do
    FileUtils.rm_rf(tmp_dir)
  end

  def run_generator(args)
    described_class.start(args, destination_root: tmp_dir)
  end

  def migration_file(name)
    Dir.glob(migration_dir.join("*_#{name}.rb")).first
  end

  describe "generating a background migration" do
    it "creates a migration file in db/background_migrate" do
      run_generator(["backfill_foo_bar"])

      expect(migration_file("backfill_foo_bar")).not_to be_nil
    end

    it "generates a timestamped filename" do
      run_generator(["backfill_foo_bar"])

      filename = File.basename(migration_file("backfill_foo_bar"))
      expect(filename).to match(/\A\d{14}_backfill_foo_bar\.rb\z/)
    end

    it "generates a valid migration class" do
      run_generator(["backfill_foo_bar"])

      content = File.read(migration_file("backfill_foo_bar"))
      expect(content).to include("class BackfillFooBar < ActiveRecord::Migration")
      expect(content).to include("def change")
    end

    it "does not create files in db/migrate" do
      run_generator(["backfill_foo_bar"])

      regular_migrations = Dir.glob(tmp_dir.join("db/migrate/*.rb"))
      expect(regular_migrations).to be_empty
    end
  end
end
