# frozen_string_literal: true

module Update
  # Update job failures
  #
  # @!attribute message
  #   @return [String]
  # @!attribute backtrace
  #   @return [String]
  #
  class Failure < ApplicationRecord
    self.table_name = "update_failures"

    belongs_to :run, class_name: "Update::Run", foreign_key: "update_run_id", inverse_of: :failures
  end
end
