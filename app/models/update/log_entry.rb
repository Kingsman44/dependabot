# frozen_string_literal: true

module Update
  # Job execution log entry
  #
  # @!attribute id
  #   @return [Integer]
  # @!attribute created_at
  #   @return [DateTime]
  # @!attribute updated_at
  #   @return [DateTime]
  # @!attribute level
  #   @return [Integer]
  # @!attribute message
  #   @return [String]
  # @!attribute timestamp
  #   @return [DateTime]
  # @!attribute update_run_id
  #   @return [Integer]
  # @!attribute run
  #   @return [Update::Run]
  class LogEntry < ApplicationRecord
    self.table_name = "update_log_entries"

    belongs_to :run, class_name: "Update::Run", foreign_key: "update_run_id", inverse_of: :log_entries
  end
end
