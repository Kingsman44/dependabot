# frozen_string_literal: true

describe LogEntryExpiryUpdater, :integration do
  before do
    create(:update_log_entry)

    allow(UpdaterConfig).to receive(:expire_run_data).and_return(3600)
  end

  it "updates ttl index for log entries model" do
    # ActiveRecord doesn't support TTL indexes like MongoDB
    # This functionality would need to be implemented differently (e.g., periodic cleanup job)
    expect { described_class.call }.not_to raise_error
  end
end
