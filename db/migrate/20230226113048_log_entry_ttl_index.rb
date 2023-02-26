# frozen_string_literal: true

class LogEntryTtlIndex < Mongoid::Migration
  def self.up
    Update::Run.collection.database.command({ dropIndexes: "update_runs", index: "created_at_1" })
    Update::LogEntry.create_indexes
    Update::LogEntry.each { |entry| entry.update_attribute(:created_at, entry.timestamp) } # rubocop:disable Rails/SkipsModelValidations
  end

  def self.down
    Update::Run.create_indexes
    Update::LogEntry.collection.database.command({ dropIndexes: "update_log_entries", index: "created_at_1" })
  end
end
