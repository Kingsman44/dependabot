# frozen_string_literal: true

require "rails_helper"

RSpec.describe Cron::NextRunCalculator do
  subject(:calculator) { described_class }

  describe ".call" do
    context "with valid daily cron" do
      let(:cron_expression) { "0 9 * * *" }

      it "returns next occurrence at 9 AM UTC" do
        from_time = Time.utc(2025, 1, 1, 8, 0, 0)
        next_run = calculator.call(cron_expression, from_time: from_time)
        expect(next_run.hour).to eq(9)
        expect(next_run.min).to eq(0)
        expect(next_run).to be_utc
      end
    end

    context "with valid hourly cron" do
      let(:cron_expression) { "0 * * * *" }

      it "returns next hour in UTC" do
        from_time = Time.utc(2025, 1, 1, 8, 30, 0)
        next_run = calculator.call(cron_expression, from_time: from_time)
        expect(next_run.hour).to eq(9)
        expect(next_run.min).to eq(0)
        expect(next_run).to be_utc
      end
    end

    context "with invalid cron" do
      let(:cron_expression) { "not a cron" }

      it "returns nil" do
        expect(calculator.call(cron_expression)).to be_nil
      end
    end

    context "with from_time parameter" do
      let(:cron_expression) { "0 9 * * *" }
      let(:custom_time) { Time.utc(2025, 6, 15, 8, 0, 0) }

      it "calculates from the specified time in UTC" do
        next_run = calculator.call(cron_expression, from_time: custom_time)
        expect(next_run.hour).to eq(9)
        expect(next_run.day).to eq(15)
        expect(next_run.month).to eq(6)
        expect(next_run).to be_utc
      end
    end

    context "with cron expression specifying a time zone" do
      let(:cron_expression) { "0 9 * * * America/New_York" }

      it "converts time zone-specific cron to UTC" do
        # At 1 PM UTC (8 AM EST), next run should be 2 PM UTC (9 AM EST)
        from_time = Time.utc(2025, 1, 1, 13, 0, 0)
        next_run = calculator.call(cron_expression, from_time: from_time)

        expect(next_run.hour).to eq(14) # 9 AM EST = 2 PM UTC
        expect(next_run.min).to eq(0)
        expect(next_run).to be_utc
      end

      it "handles daylight saving time transitions" do
        # During DST (summer), EST becomes EDT (UTC-4), so 9 AM EDT = 1 PM UTC
        from_time = Time.utc(2025, 7, 1, 12, 0, 0)
        next_run = calculator.call(cron_expression, from_time: from_time)

        expect(next_run.hour).to eq(13) # 9 AM EDT = 1 PM UTC
        expect(next_run.min).to eq(0)
        expect(next_run).to be_utc
      end
    end
  end
end
