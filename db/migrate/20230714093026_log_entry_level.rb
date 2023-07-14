# frozen_string_literal: true

class LogEntryLevel < Mongoid::Migration
  def self.up
    Update::LogEntry.each do |entry|
      log_level = entry.level
      next if log_level.nil? || log_level.is_a?(Integer)

      entry.update_attributes!(level: LogLevel.to_numeric(log_level))
    end

    Update::LogEntry.create_indexes
  end

  def self.down
    require "logger/severity"

    const_map = Logger::Severity.constants.to_h { |constant| [constant.to_s, Logger::Severity.const_get(constant)] }

    Update::LogEntry.each do |entry|
      log_level = entry.level
      next if log_level.nil? || log_level.is_a?(String)

      entry.update_attributes!(level: const_map.key(log_level))
    end

    Update::LogEntry.collection.database.command({ dropIndexes: "update_log_entries", index: "level_1" })
  end
end
