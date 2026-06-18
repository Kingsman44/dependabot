# frozen_string_literal: true

describe Standalone::Database, :standalone do
  after { described_class.cleanup! }

  it "uses the fixed tmp database path" do
    expect(ActiveRecord::Base.connection_db_config.database).to eq("/tmp/dependabot-standalone.sqlite3")
  end

  it "loads generated schema", :aggregate_failures do
    described_class.reset!

    expect(ActiveRecord::Base.connection.data_source_exists?("projects")).to be(true)
    expect(ActiveRecord::Base.connection.data_source_exists?("update_runs")).to be(true)
  end

  it "resets to fresh state" do
    described_class.reset!
    Project.create!(name: "group/project")

    described_class.reset!

    expect(Project.count).to eq(0)
  end
end
