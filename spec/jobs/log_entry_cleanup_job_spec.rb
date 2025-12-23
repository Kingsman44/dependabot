# frozen_string_literal: true

require "rails_helper"

RSpec.describe LogEntryCleanupJob, type: :job do
  subject(:job) { described_class }

  let(:expire_run_data) { 1.month.to_i }

  before do
    allow(UpdaterConfig).to receive(:expire_run_data).and_return(expire_run_data)
  end

  def run_cleanup
    job.perform_now
  end

  context "when there are no log entries to cleanup" do
    it "completes without deleting anything" do
      expect { run_cleanup }.not_to change(Update::LogEntry, :count)
    end
  end

  context "when there are expired log entries", :integration do
    let!(:old_log_entry) do
      create(:update_log_entry, created_at: 2.months.ago)
    end

    let!(:recent_log_entry) do
      create(:update_log_entry, created_at: 1.day.ago)
    end

    it "deletes only expired log entries" do
      freeze_time do
        expect { run_cleanup }.to change(Update::LogEntry, :count).by(-1)
        expect(Update::LogEntry.exists?(old_log_entry.id)).to be(false)
        expect(Update::LogEntry.exists?(recent_log_entry.id)).to be(true)
      end
    end
  end

  context "when all log entries are expired", :integration do
    before do
      create_list(:update_log_entry, 3, created_at: 2.months.ago)
    end

    it "deletes all expired log entries" do
      freeze_time do
        expect { run_cleanup }.to change(Update::LogEntry, :count).by(-3)
      end
    end
  end

  context "when all log entries are recent", :integration do
    before do
      create_list(:update_log_entry, 3, created_at: 1.day.ago)
    end

    it "does not delete recent log entries" do
      freeze_time do
        expect { run_cleanup }.not_to change(Update::LogEntry, :count)
      end
    end
  end

  context "when expire_run_data is configured differently" do
    let(:expire_run_data) { 1.week.to_i }

    let!(:one_month_old_log_entry) do
      create(:update_log_entry, created_at: 1.month.ago)
    end

    let!(:two_weeks_old_log_entry) do
      create(:update_log_entry, created_at: 2.weeks.ago)
    end

    let!(:recent_log_entry) do
      create(:update_log_entry, created_at: 1.day.ago)
    end

    it "deletes log entries based on configured expiration", :integration do
      freeze_time do
        expect { run_cleanup }.to change(Update::LogEntry, :count).by(-2)
        expect(Update::LogEntry.exists?(one_month_old_log_entry.id)).to be(false)
        expect(Update::LogEntry.exists?(two_weeks_old_log_entry.id)).to be(false)
        expect(Update::LogEntry.exists?(recent_log_entry.id)).to be(true)
      end
    end
  end

  context "when cleanup fails" do
    before do
      allow(Update::LogEntry).to receive(:where).and_raise(StandardError, "Database error")
    end

    it "raises the error" do
      expect { run_cleanup }.to raise_error(StandardError, "Database error")
    end
  end
end
