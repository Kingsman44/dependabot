# frozen_string_literal: true

describe Dependabot::Proxy::LogParser do
  subject(:result) { described_class.call(log_output) }

  describe "with valid log lines" do
    let(:log_output) { ["2024/01/15 10:30:45 proxy starting"] }

    it "parses into structured entry with correct fields" do
      expect(result).to eq([{
        timestamp: Time.utc(2024, 1, 15, 10, 30, 45),
        level: "debug",
        message: "proxy starting"
      }])
    end
  end

  describe "with request log line" do
    let(:log_output) { ["2024/01/15 10:30:46 [001] GET https://registry.npmjs.org/lodash"] }

    it "prefixes message with [proxy]" do
      expect(result.first[:message]).to eq("[001] GET https://registry.npmjs.org/lodash")
    end
  end

  describe "with multiple valid lines" do
    let(:log_output) do
      [
        "2024/01/15 10:30:45 proxy starting",
        "2024/01/15 10:30:46 [001] GET https://registry.npmjs.org/lodash",
        "2024/01/15 10:30:47 [001] 200 https://registry.npmjs.org/lodash"
      ]
    end

    it "parses all lines" do
      expect(result.length).to eq(3)
      expect(result.first[:message]).to eq("proxy starting")
      expect(result.last[:message]).to eq("[001] 200 https://registry.npmjs.org/lodash")
    end
  end

  describe "with malformed lines" do
    let(:log_output) { ["some random log without timestamp"] }

    it "includes raw line with proxy prefix and current timestamp" do
      freeze_time do
        expect(result).to eq([{
          timestamp: Time.current,
          level: "debug",
          message: "some random log without timestamp"
        }])
      end
    end
  end

  describe "with nil input" do
    let(:log_output) { nil }

    it "returns empty array" do
      expect(result).to eq([])
    end
  end

  describe "with empty string input" do
    let(:log_output) { "" }

    it "returns empty array" do
      expect(result).to eq([])
    end
  end

  describe "with blank lines" do
    let(:log_output) do
      [
        "2024/01/15 10:30:45 proxy starting",
        "",
        "",
        "2024/01/15 10:30:46 [001] GET https://example.com",
        ""
      ]
    end

    it "skips blank lines" do
      expect(result.length).to eq(2)
      expect(result.first[:message]).to eq("proxy starting")
      expect(result.last[:message]).to eq("[001] GET https://example.com")
    end
  end

  describe "timestamp parsing" do
    let(:log_output) { ["2024/01/15 10:30:45 test message"] }

    it "parses timestamp as UTC" do
      timestamp = result.first[:timestamp]

      expect(timestamp).to be_a(Time)
      expect(timestamp.utc?).to be(true)
      expect(timestamp).to eq(Time.utc(2024, 1, 15, 10, 30, 45))
    end
  end
end
