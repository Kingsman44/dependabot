# frozen_string_literal: true

class LogTimestampIndex < Mongoid::Migration
  def self.up
    begin
      Update::LogEntry.collection.indexes.drop_one("level_1")
    rescue StandardError => e
      ApplicationHelper.log(:error, "Failed to drop existing index: #{e.message}")
    end

    Update::LogEntry.create_indexes
  end

  def self.down
    begin
      Update::LogEntry.collection.indexes.drop_one("level_1_timestamp_1")
    rescue StandardError => e
      ApplicationHelper.log(:error, "Error dropping compound index: #{e.message}")
    end

    Update::LogEntry.create_indexes
  end
end
