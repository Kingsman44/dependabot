# frozen_string_literal: true

module Update
  # Job execution log entry
  #
  # @!attribute timestamp
  #   @return [DateTime]
  # @!attribute level
  #   @return [String]
  # @!attribute message
  #   @return [String]
  #
  class LogEntry < ApplicationRecord
    self.table_name = "update_log_entries"

    belongs_to :run, class_name: "Update::Run", foreign_key: "update_run_id", inverse_of: :log_entries
  end
end
