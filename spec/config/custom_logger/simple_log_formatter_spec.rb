# frozen_string_literal: true

describe CustomLogger::SimpleLogFormatter do
  subject(:formatter) { described_class.new }

  it "formats timestamps with the Rails configured time zone" do
    local_time = Time.new(2026, 6, 10, 10, 12, 27, "+03:00")

    formatted = formatter.call("INFO", local_time, nil, "message")

    expect(formatted).to match(/2026-06-10 07:12:27\.000 UTC.*INFO\s+-- message\n/m)
  end
end
