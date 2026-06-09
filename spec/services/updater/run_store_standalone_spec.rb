# frozen_string_literal: true

describe Updater::RunStore, :standalone do
  subject(:store) { described_class.new }

  let(:update_job) { build(:update_job) }

  after { described_class.reset! }

  it "holds the current standalone run in memory", :aggregate_failures do
    run = store.create_run!(update_job: update_job)

    expect(store.run).to eq(run)
    expect(store.find(nil)).to eq(run)
    expect(run).to be_running
    expect(run.job_token).to be_present
  end

  it "returns a process-wide singleton" do
    instance = described_class.instance

    expect(described_class.instance).to be(instance)
  end

  it "resets the singleton", :aggregate_failures do
    first = described_class.instance
    described_class.reset!

    expect(described_class.instance).not_to be(first)
  end
end
