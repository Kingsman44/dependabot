# frozen_string_literal: true

describe Updater::JobTokenIssuer, :integration do
  subject(:token) { described_class.call(run_store: run_store, run: run) }

  let(:run_store) { Updater::RunStore.new }
  let(:run) { run_store.create_run!(update_job: create(:update_job)) }

  it "mints and persists a verifiable token", :aggregate_failures do
    expect(token).to be_present
    expect(run_store.verify_token(run, token)).to be(true)
  end
end
